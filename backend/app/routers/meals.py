"""Meal listing & lifecycle service (FR-2, FR-3, FR-6, FR-7, FR-10)."""
import base64
import binascii
import json
import os
import uuid
from datetime import datetime, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from app import config
from app.db import get_cursor, out, out_all, to_utc_naive, utc_now
from app.security import current_user, require
from app.services import ai, maps
from app.services.notify import notify

router = APIRouter(prefix="/meals", tags=["meals"])

MAX_IMAGE_BYTES = 5 * 1024 * 1024
DONORS = ("RESTAURANT", "INDIVIDUAL")
RECEIVERS = ("CHARITY", "INDIVIDUAL")
# an individual can hold this many open requests at once, so nobody takes everything
MAX_OPEN_REQUESTS_INDIVIDUAL = 2


class ScanRequest(BaseModel):
    image_base64: str
    lat: Optional[float] = None
    lng: Optional[float] = None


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
    # plain read first, so usually nothing is locked; then update by id like reserve() does
    cur.execute("SELECT Meal_ID FROM Meals WHERE Status = 'AVAILABLE' AND Expiry_Time <= UTC_TIMESTAMP()")
    ids = [row["Meal_ID"] for row in cur.fetchall()]
    if ids:
        marks = ", ".join(["%s"] * len(ids))
        cur.execute(f"UPDATE Meals SET Status = 'EXPIRED' WHERE Status = 'AVAILABLE' AND Meal_ID IN ({marks})", ids)


@router.get("/categories")
def categories():
    return [{"code": code, "name_ar": name} for code, name in ai.CATEGORIES.items()]


@router.post("/scan")
def scan(body: ScanRequest, user=Depends(require(*DONORS))):
    data = body.image_base64.split(",")[-1]  # accepts "data:image/jpeg;base64,..." too
    try:
        image = base64.b64decode(data, validate=True)
    except (binascii.Error, ValueError):
        raise HTTPException(400, "Image is not valid base64")
    if len(image) > MAX_IMAGE_BYTES:
        raise HTTPException(413, "Image is larger than 5 MB")
    mime = ai.mime_type(image)
    if mime is None:
        raise HTTPException(400, "Only JPEG, PNG or WEBP images are accepted")

    os.makedirs(config.UPLOAD_DIR, exist_ok=True)
    filename = f"{uuid.uuid4().hex}.{mime.split('/')[1]}"
    with open(os.path.join(config.UPLOAD_DIR, filename), "wb") as f:
        f.write(image)

    result = ai.classify(image)
    return {
        "category": result["category"],
        "category_ar": ai.CATEGORIES[result["category"]],
        "quantity": result["quantity_kg"],
        "title": result["title_ar"],
        "confidence": result["confidence"],
        "low_confidence": result["confidence"] < config.AI_LOW_CONFIDENCE,
        "image_url": f"/uploads/{filename}",
    }


@router.post("/commit", status_code=201)
def commit(body: MealCommit, user=Depends(require(*DONORS))):
    if body.category not in ai.CATEGORIES:
        raise HTTPException(400, "Unknown category")
    expiry = to_utc_naive(body.expiry_time)
    if expiry <= utc_now() + timedelta(minutes=10):
        raise HTTPException(400, "Expiry time must be at least 10 minutes from now")
    if body.image_url and not body.image_url.startswith("/uploads/"):
        raise HTTPException(400, "Invalid image url")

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
        cur.execute(
            """SELECT c.User_ID FROM Charities c JOIN Users u ON u.User_ID = c.User_ID
               WHERE u.Verification_Status = 'APPROVED' AND u.Is_Active AND c.Location_Lat IS NOT NULL
                 AND ST_Distance_Sphere(POINT(c.Location_Lng, c.Location_Lat), POINT(%s, %s)) <= c.Coverage_Radius_KM * 1000""",
            (body.lng, body.lat),
        )
        for row in cur.fetchall():
            notify(cur, row["User_ID"], "NEW_MEAL", f"وجبة جديدة قريبة منك: {body.title} ({body.quantity_kg} كجم)")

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
            lat = lat if lat is not None else charity["Location_Lat"]
            lng = lng if lng is not None else charity["Location_Lng"]
            radius_km = radius_km or charity["Coverage_Radius_KM"]
        if lat is None or lng is None:
            raise HTTPException(400, "lat and lng are required")
        radius_km = radius_km or 10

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
        sql += " HAVING Distance_KM <= %s ORDER BY Distance_KM LIMIT 100"
        params.append(radius_km)

        cur.execute(sql, params)
        meals = out_all(cur.fetchall())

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
        return out_all(cur.fetchall())


@router.get("/{meal_id}")
def meal_detail(meal_id: int, user=Depends(current_user)):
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
        raise HTTPException(404, "Meal not found")
    return out(meal)


@router.post("/{meal_id}/reserve", status_code=201)
def reserve(meal_id: int, user=Depends(require(*RECEIVERS))):
    """Atomic reservation (FR-7, TC-3).

    The UPDATE only matches while the meal is still AVAILABLE, and MySQL locks the row,
    so when two charities press the button together exactly one gets affected_rows = 1.
    """
    with get_cursor() as cur:
        if user["User_Type"] == "INDIVIDUAL":
            cur.execute(
                "SELECT COUNT(*) AS n FROM Orders WHERE Requester_User_ID = %s AND Logistics_Status <> 'DELIVERED'",
                (user["User_ID"],),
            )
            if cur.fetchone()["n"] >= MAX_OPEN_REQUESTS_INDIVIDUAL:
                raise HTTPException(400, "You already have open requests, finish them first")

        affected = cur.execute(
            """UPDATE Meals SET Status = 'RESERVED'
               WHERE Meal_ID = %s AND Status = 'AVAILABLE' AND Expiry_Time > UTC_TIMESTAMP() AND Owner_User_ID <> %s""",
            (meal_id, user["User_ID"]),
        )
        if affected == 0:
            raise HTTPException(409, "Meal is no longer available")

        cur.execute("INSERT INTO Orders (Meal_ID, Requester_User_ID) VALUES (%s, %s)", (meal_id, user["User_ID"]))
        order_id = cur.lastrowid
        cur.execute("SELECT * FROM Meals WHERE Meal_ID = %s", (meal_id,))
        meal = cur.fetchone()
        notify(cur, meal["Owner_User_ID"], "RESERVED", f"تم حجز وجبتك \"{meal['Title']}\" من قبل {user['Name']}")

    # route is calculated after the commit, so the row lock is not held during the API call
    route = None
    origin = requester_location(user)
    if origin:
        route = maps.optimize_route(origin, [{"order_id": order_id, "lat": meal["Location_Lat"], "lng": meal["Location_Lng"]}])
        with get_cursor() as cur:
            cur.execute("UPDATE Orders SET Delivery_Route_Data = %s WHERE Order_ID = %s", (json.dumps(route), order_id))

    return {"order_id": order_id, "meal_id": meal_id, "status": "RESERVED", "route": route}


def requester_location(user):
    """Charities start from their saved location. Individuals usually pick up themselves."""
    if user["User_Type"] != "CHARITY":
        return None
    with get_cursor() as cur:
        cur.execute("SELECT Location_Lat, Location_Lng FROM Charities WHERE User_ID = %s", (user["User_ID"],))
        c = cur.fetchone()
    if c and c["Location_Lat"] is not None:
        return (c["Location_Lat"], c["Location_Lng"])
    return None
