"""Meal listing & lifecycle service (FR-2, FR-3, FR-6, FR-7, FR-10)."""
import base64
import binascii
import json
import os
import time
import uuid
from datetime import datetime, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from app import config
from app.db import get_cursor, utc_row, utc_rows, to_utc_naive, utc_now
from app.security import DONORS, RECEIVERS, charity_location, current_user, require
from app.services import ai, maps
from app.services.notify import notify

router = APIRouter(prefix="/meals", tags=["meals"])

MAX_IMAGE_BYTES = 5 * 1024 * 1024
# an individual can hold this many open requests at once, so nobody takes everything
MAX_OPEN_REQUESTS_INDIVIDUAL = 2


class ScanRequest(BaseModel):
    image_base64: str


class MealCommit(BaseModel):
    title: str = Field(min_length=2, max_length=150)
    description: Optional[str] = Field(default=None, max_length=500)
    category: str
    quantity_kg: float = Field(gt=0, le=500)
    expiry_time: datetime
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
    image_url: Optional[str] = None
    ai_confidence: Optional[float] = None


def expire_old_meals(cur):
    """Meals past their expiry time are hidden from everyone (AVAILABLE -> EXPIRED)."""
    # read the ids first, so the UPDATE locks only those rows and not every AVAILABLE meal
    cur.execute("SELECT Meal_ID FROM Meals WHERE Status = 'AVAILABLE' AND Expiry_Time <= UTC_TIMESTAMP()")
    for row in cur.fetchall():
        cur.execute("UPDATE Meals SET Status = 'EXPIRED' WHERE Status = 'AVAILABLE' AND Meal_ID = %s", (row["Meal_ID"],))


def remove_old_uploads(cur):
    """Photos scanned more than a day ago but never published are deleted."""
    cur.execute("SELECT Image_URL FROM Meals WHERE Image_URL IS NOT NULL")
    used = {os.path.basename(row["Image_URL"]) for row in cur.fetchall()}
    limit = time.time() - 24 * 3600
    for name in os.listdir(config.UPLOAD_DIR):
        path = os.path.join(config.UPLOAD_DIR, name)
        if name not in used and os.path.getmtime(path) < limit:
            os.remove(path)


@router.post("/scan")
def scan(body: ScanRequest, user=Depends(require(*DONORS))):
    encoded = body.image_base64.split(",")[-1]  # accepts "data:image/jpeg;base64,..." too
    try:
        image = base64.b64decode(encoded, validate=True)
    except (binascii.Error, ValueError):
        raise HTTPException(400, "الصورة غير صالحة")
    if len(image) > MAX_IMAGE_BYTES:
        raise HTTPException(413, "حجم الصورة أكبر من 5 ميجابايت")
    mime = ai.mime_type(image)
    if mime is None:
        raise HTTPException(400, "الصورة يجب أن تكون JPEG أو PNG أو WEBP")

    with get_cursor() as cur:
        remove_old_uploads(cur)
    extension = mime.split("/")[1]  # "image/jpeg" -> "jpeg"
    filename = uuid.uuid4().hex + "." + extension
    with open(os.path.join(config.UPLOAD_DIR, filename), "wb") as f:
        f.write(image)

    result = ai.classify(image)
    return {
        "category": result["category"],
        "quantity": result["quantity_kg"],
        "title": result["title_ar"],
        "confidence": result["confidence"],
        "low_confidence": result["confidence"] < config.AI_LOW_CONFIDENCE,
        "image_url": f"/uploads/{filename}",
    }


@router.post("/commit", status_code=201)
def commit(body: MealCommit, user=Depends(require(*DONORS))):
    if body.category not in ai.CATEGORIES:
        raise HTTPException(400, "الصنف غير معروف")
    expiry = to_utc_naive(body.expiry_time)
    if expiry <= utc_now() + timedelta(minutes=10):
        raise HTTPException(400, "وقت الانتهاء يجب أن يكون بعد 10 دقائق على الأقل")
    if body.image_url and not body.image_url.startswith("/uploads/"):
        raise HTTPException(400, "رابط الصورة غير صالح")

    with get_cursor() as cur:
        cur.execute(
            """INSERT INTO Meals (Owner_User_ID, Title, Description, AI_Category, AI_Confidence, Quantity_KG,
                                  Image_URL, Location_Lat, Location_Lng, Expiry_Time)
               VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)""",
            (user["User_ID"], body.title, body.description, body.category, body.ai_confidence, body.quantity_kg,
             body.image_url, body.lat, body.lng, expiry),
        )
        meal_id = cur.lastrowid

        # tell approved charities whose coverage circle contains this meal
        # (MySQL POINT takes lng first, and ST_Distance_Sphere returns meters, so km * 1000)
        cur.execute(
            """SELECT c.User_ID FROM Charities c JOIN Users u ON u.User_ID = c.User_ID
               WHERE u.Verification_Status = 'APPROVED' AND u.Is_Active AND c.Location_Lat IS NOT NULL
                 AND ST_Distance_Sphere(POINT(c.Location_Lng, c.Location_Lat), POINT(%s, %s)) <= c.Coverage_Radius_KM * 1000""",
            (body.lng, body.lat),
        )
        for row in cur.fetchall():
            notify(cur, row["User_ID"], "NEW_MEAL", f"وجبة جديدة قريبة منك: {body.title} ({body.quantity_kg} كجم)")

    # the popup text comes from the report (UC-1 step 11)
    return {"meal_id": meal_id, "status": "AVAILABLE", "message": "Meal Listed Successfully"}


@router.get("/nearby")
def nearby(
    lat: Optional[float] = None,
    lng: Optional[float] = None,
    radius_km: Optional[float] = None,
    category: Optional[str] = None,
    min_qty: Optional[float] = None,
    user=Depends(require(*RECEIVERS)),
):
    """Available meals ranked by distance (FR-6). Charities default to their coverage area."""
    with get_cursor() as cur:
        expire_old_meals(cur)

        if user["User_Type"] == "CHARITY":
            cur.execute("SELECT * FROM Charities WHERE User_ID = %s", (user["User_ID"],))
            charity = cur.fetchone()
            # the app may send the charity's current position; otherwise search around its base
            if lat is None:
                lat = charity["Location_Lat"]
            if lng is None:
                lng = charity["Location_Lng"]
            if not radius_km:
                radius_km = charity["Coverage_Radius_KM"]
        if lat is None or lng is None:
            raise HTTPException(400, "الموقع مطلوب")
        if not radius_km:
            radius_km = 10  # no radius from the app or the charity row: 10 km around the phone

        sql = """SELECT m.*, u.Name AS Donor_Name, u.User_Type AS Donor_Type,
                        ST_Distance_Sphere(POINT(m.Location_Lng, m.Location_Lat), POINT(%s, %s)) / 1000 AS Distance_KM
                 FROM Meals m JOIN Users u ON u.User_ID = m.Owner_User_ID
                 WHERE m.Status = 'AVAILABLE' AND m.Expiry_Time > UTC_TIMESTAMP() AND m.Owner_User_ID <> %s"""
        params = [lng, lat, user["User_ID"]]
        if category:
            sql += " AND m.AI_Category = %s"
            params.append(category)
        if min_qty:
            sql += " AND m.Quantity_KG >= %s"
            params.append(min_qty)
        # Distance_KM is computed in the SELECT, so MySQL only lets us filter on it with HAVING, not WHERE
        sql += " HAVING Distance_KM <= %s ORDER BY Distance_KM LIMIT 100"
        params.append(radius_km)

        cur.execute(sql, params)
        meals = utc_rows(cur.fetchall())

    for m in meals:
        m["Distance_KM"] = round(m["Distance_KM"], 2)
    return {"center": {"lat": lat, "lng": lng}, "radius_km": radius_km, "meals": meals}


@router.get("/mine")
def my_meals(user=Depends(require(*DONORS))):
    with get_cursor() as cur:
        expire_old_meals(cur)
        cur.execute(
            """SELECT m.*, o.Order_ID, o.Logistics_Status, o.Assigned_Driver, r.Name AS Requester_Name, r.Phone AS Requester_Phone
               FROM Meals m
               LEFT JOIN Orders o ON o.Meal_ID = m.Meal_ID
               LEFT JOIN Users r ON r.User_ID = o.Requester_User_ID
               WHERE m.Owner_User_ID = %s
               ORDER BY m.Created_At DESC""",
            (user["User_ID"],),
        )
        return utc_rows(cur.fetchall())


@router.get("/{meal_id}")
def meal_detail(meal_id: int, user=Depends(current_user)):
    """Fresh copy of one meal with the donor's rating; the app opens it from the nearby list."""
    with get_cursor() as cur:
        expire_old_meals(cur)
        cur.execute(
            """SELECT m.*, u.Name AS Donor_Name, u.User_Type AS Donor_Type, r.Rating AS Donor_Rating
               FROM Meals m JOIN Users u ON u.User_ID = m.Owner_User_ID
               LEFT JOIN Restaurants r ON r.User_ID = u.User_ID
               WHERE m.Meal_ID = %s""",
            (meal_id,),
        )
        meal = cur.fetchone()
    if meal is None:
        raise HTTPException(404, "الوجبة غير موجودة")
    return utc_row(meal)


@router.delete("/{meal_id}")
def withdraw(meal_id: int, user=Depends(require(*DONORS))):
    """The donor takes a meal back while it is still AVAILABLE (wrong data, or the food is gone)."""
    with get_cursor() as cur:
        affected = cur.execute(
            "DELETE FROM Meals WHERE Meal_ID = %s AND Owner_User_ID = %s AND Status = 'AVAILABLE'",
            (meal_id, user["User_ID"]),
        )
    if affected == 0:
        raise HTTPException(409, "لا يمكن سحب الوجبة بعد حجزها")
    return {}


@router.post("/{meal_id}/reserve", status_code=201)
def reserve(meal_id: int, user=Depends(require(*RECEIVERS))):
    """Two users can press reserve at the same moment (FR-7, TC-3). MySQL locks the row during the UPDATE
    and it only matches while Status='AVAILABLE', so one caller changes the row and the other gets 0 rows and a 409."""
    with get_cursor() as cur:
        if user["User_Type"] == "INDIVIDUAL":
            # requests whose meal has expired without a hand-over do not count
            cur.execute(
                """SELECT COUNT(*) AS n FROM Orders o JOIN Meals m ON m.Meal_ID = o.Meal_ID
                   WHERE o.Requester_User_ID = %s AND o.Logistics_Status <> 'DELIVERED' AND m.Expiry_Time > UTC_TIMESTAMP()""",
                (user["User_ID"],),
            )
            if cur.fetchone()["n"] >= MAX_OPEN_REQUESTS_INDIVIDUAL:
                raise HTTPException(400, "لديك طلبات مفتوحة، أكملها أولاً")

        affected = cur.execute(
            """UPDATE Meals SET Status = 'RESERVED'
               WHERE Meal_ID = %s AND Status = 'AVAILABLE' AND Expiry_Time > UTC_TIMESTAMP() AND Owner_User_ID <> %s""",
            (meal_id, user["User_ID"]),
        )
        if affected == 0:
            raise HTTPException(409, "عذراً، الوجبة لم تعد متاحة")

        cur.execute("INSERT INTO Orders (Meal_ID, Requester_User_ID) VALUES (%s, %s)", (meal_id, user["User_ID"]))
        order_id = cur.lastrowid
        cur.execute("SELECT * FROM Meals WHERE Meal_ID = %s", (meal_id,))
        meal = cur.fetchone()
        notify(cur, meal["Owner_User_ID"], "RESERVED", f"تم حجز وجبتك \"{meal['Title']}\" من قبل {user['Name']}")

    # route is calculated after the commit, so the row lock is not held during the API call
    route = None
    with get_cursor() as cur:
        origin = charity_location(cur, user)
        if origin:
            route = maps.optimize_route(origin, [{"order_id": order_id, "lat": meal["Location_Lat"], "lng": meal["Location_Lng"]}])
            cur.execute("UPDATE Orders SET Delivery_Route_Data = %s WHERE Order_ID = %s", (json.dumps(route), order_id))

    return {"order_id": order_id, "route": route}
