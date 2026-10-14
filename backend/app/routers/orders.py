"""Orders: courier route (FR-8), driver, delivery status and rating."""
import json
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from app.db import get_cursor, out, out_all, utc_now
from app.security import current_user, require
from app.services import maps
from app.services.notify import notify

router = APIRouter(prefix="/orders", tags=["orders"])

RECEIVERS = ("CHARITY", "INDIVIDUAL")

# allowed moves of Logistics_Status. Individuals pick up themselves, so PENDING -> DELIVERED is fine.
NEXT_STATUS = {"PENDING": ("EN_ROUTE", "DELIVERED"), "EN_ROUTE": ("DELIVERED",), "DELIVERED": ()}

ORDER_SQL = """SELECT o.*, m.Title, m.AI_Category, m.Quantity_KG, m.Image_URL, m.Expiry_Time,
                      m.Location_Lat AS Pickup_Lat, m.Location_Lng AS Pickup_Lng, m.Owner_User_ID,
                      d.Name AS Donor_Name, d.Phone AS Donor_Phone, rq.Name AS Requester_Name,
                      rt.Score AS Rating_Score
               FROM Orders o
               JOIN Meals m ON m.Meal_ID = o.Meal_ID
               JOIN Users d ON d.User_ID = m.Owner_User_ID
               JOIN Users rq ON rq.User_ID = o.Requester_User_ID
               LEFT JOIN Ratings rt ON rt.Order_ID = o.Order_ID"""


class OrderUpdate(BaseModel):
    assigned_driver: Optional[str] = Field(default=None, max_length=120)
    logistics_status: Optional[Literal["EN_ROUTE", "DELIVERED"]] = None


class RatingIn(BaseModel):
    score: int = Field(ge=1, le=5)


def order_out(row):
    row = out(row)
    if isinstance(row.get("Delivery_Route_Data"), str):
        row["Delivery_Route_Data"] = json.loads(row["Delivery_Route_Data"])
    return row


def load_order(cur, order_id, user, for_update=False):
    cur.execute(ORDER_SQL + " WHERE o.Order_ID = %s" + (" FOR UPDATE" if for_update else ""), (order_id,))
    order = cur.fetchone()
    if order is None:
        raise HTTPException(404, "Order not found")
    allowed = (order["Requester_User_ID"], order["Owner_User_ID"])
    if user["User_ID"] not in allowed and user["User_Type"] != "ADMIN":
        raise HTTPException(403, "Not your order")
    return order


def charity_origin(cur, user):
    cur.execute("SELECT Location_Lat, Location_Lng FROM Charities WHERE User_ID = %s", (user["User_ID"],))
    c = cur.fetchone()
    if c and c["Location_Lat"] is not None:
        return (c["Location_Lat"], c["Location_Lng"])
    return None


@router.get("/mine")
def my_orders(user=Depends(require(*RECEIVERS))):
    with get_cursor() as cur:
        cur.execute(ORDER_SQL + " WHERE o.Requester_User_ID = %s ORDER BY o.Order_Date DESC", (user["User_ID"],))
        return [order_out(r) for r in cur.fetchall()]


@router.get("/route")
def todays_route(lat: Optional[float] = None, lng: Optional[float] = None, user=Depends(require(*RECEIVERS))):
    """One optimized trip that collects every open order of this charity."""
    with get_cursor() as cur:
        origin = (lat, lng) if lat is not None and lng is not None else charity_origin(cur, user)
        cur.execute(ORDER_SQL + " WHERE o.Requester_User_ID = %s AND o.Logistics_Status <> 'DELIVERED'", (user["User_ID"],))
        orders = cur.fetchall()
    if origin is None:
        raise HTTPException(400, "lat and lng are required")
    stops = [{"order_id": o["Order_ID"], "title": o["Title"], "lat": o["Pickup_Lat"], "lng": o["Pickup_Lng"]} for o in orders]
    return maps.optimize_route(origin, stops)


@router.get("/{order_id}")
def order_detail(order_id: int, user=Depends(current_user)):
    with get_cursor() as cur:
        return order_out(load_order(cur, order_id, user))


@router.get("/{order_id}/route")
def order_route(order_id: int, lat: Optional[float] = None, lng: Optional[float] = None, user=Depends(current_user)):
    """Route for one order (TC-4). Pass lat/lng to start from the courier's current position."""
    with get_cursor() as cur:
        order = load_order(cur, order_id, user)
        origin = (lat, lng) if lat is not None and lng is not None else charity_origin(cur, user)
    if origin is None:
        raise HTTPException(400, "lat and lng are required")
    stop = {"order_id": order_id, "title": order["Title"], "lat": order["Pickup_Lat"], "lng": order["Pickup_Lng"]}
    route = maps.optimize_route(origin, [stop])
    with get_cursor() as cur:
        cur.execute("UPDATE Orders SET Delivery_Route_Data = %s WHERE Order_ID = %s", (json.dumps(route), order_id))
    return route


@router.patch("/{order_id}")
def update_order(order_id: int, body: OrderUpdate, user=Depends(require(*RECEIVERS))):
    with get_cursor() as cur:
        order = load_order(cur, order_id, user, for_update=True)
        if order["Requester_User_ID"] != user["User_ID"]:
            raise HTTPException(403, "Only the requester can update the order")

        if body.assigned_driver is not None:
            cur.execute("UPDATE Orders SET Assigned_Driver = %s WHERE Order_ID = %s", (body.assigned_driver, order_id))

        if body.logistics_status and body.logistics_status != order["Logistics_Status"]:
            if body.logistics_status not in NEXT_STATUS[order["Logistics_Status"]]:
                raise HTTPException(400, f"Cannot go from {order['Logistics_Status']} to {body.logistics_status}")

            if body.logistics_status == "DELIVERED":
                # order and meal change together in one transaction
                cur.execute(
                    "UPDATE Orders SET Logistics_Status = 'DELIVERED', Delivered_At = %s WHERE Order_ID = %s",
                    (utc_now(), order_id),
                )
                cur.execute("UPDATE Meals SET Status = 'DELIVERED' WHERE Meal_ID = %s", (order["Meal_ID"],))
                notify(cur, order["Owner_User_ID"], "DELIVERED", f"تم استلام وجبتك \"{order['Title']}\". شكراً لك!")
            else:
                cur.execute("UPDATE Orders SET Logistics_Status = 'EN_ROUTE' WHERE Order_ID = %s", (order_id,))
                driver = body.assigned_driver or order["Assigned_Driver"] or "المندوب"
                notify(cur, order["Owner_User_ID"], "EN_ROUTE", f"{driver} في الطريق لاستلام \"{order['Title']}\"")

        cur.execute(ORDER_SQL + " WHERE o.Order_ID = %s", (order_id,))
        return order_out(cur.fetchone())


@router.post("/{order_id}/rating", status_code=201)
def rate_order(order_id: int, body: RatingIn, user=Depends(require(*RECEIVERS))):
    with get_cursor() as cur:
        order = load_order(cur, order_id, user)
        if order["Requester_User_ID"] != user["User_ID"]:
            raise HTTPException(403, "Only the requester can rate")
        if order["Logistics_Status"] != "DELIVERED":
            raise HTTPException(400, "You can rate after delivery")
        if order["Rating_Score"] is not None:
            raise HTTPException(409, "Already rated")
        cur.execute("INSERT INTO Ratings (Order_ID, Score) VALUES (%s, %s)", (order_id, body.score))

        # restaurant rating = average of all its ratings
        cur.execute(
            """UPDATE Restaurants SET Rating = (
                 SELECT AVG(rt.Score) FROM Ratings rt
                 JOIN Orders o ON o.Order_ID = rt.Order_ID
                 JOIN Meals m ON m.Meal_ID = o.Meal_ID
                 WHERE m.Owner_User_ID = %s)
               WHERE User_ID = %s""",
            (order["Owner_User_ID"], order["Owner_User_ID"]),
        )
    return {"message": "Thank you for rating"}
