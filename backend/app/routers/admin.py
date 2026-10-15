"""Admin: verify institutions, manage users, impact analytics (FR-12)."""
from datetime import date, timedelta
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from app import config
from app.db import get_cursor, utc_rows, utc_now
from app.routers.meals import expire_old_meals
from app.security import require
from app.services import email
from app.services.notify import notify

router = APIRouter(prefix="/admin", tags=["admin"])

# rough average from food-waste studies: each kg of food not wasted avoids about 2.5 kg CO2e
CO2_PER_KG_FOOD = 2.5

USER_SQL = """SELECT u.User_ID, u.Name, u.Email, u.Phone, u.User_Type, u.Verification_Status, u.Is_Active, u.Created_At,
                     r.Commercial_Register, r.Rating, c.License_Number, c.Authorized_Person, c.Coverage_Radius_KM
              FROM Users u
              LEFT JOIN Restaurants r ON r.User_ID = u.User_ID
              LEFT JOIN Charities c ON c.User_ID = u.User_ID"""


class UserUpdate(BaseModel):
    is_active: bool


@router.get("/verifications")
def pending_verifications(admin=Depends(require("ADMIN"))):
    # a restaurant appears only after it confirmed its corporate email (FR-1)
    with get_cursor() as cur:
        cur.execute(
            USER_SQL + """ WHERE u.Verification_Status = 'PENDING'
                           AND (u.User_Type = 'CHARITY' OR u.Email_Verified)
                           ORDER BY u.Created_At"""
        )
        return utc_rows(cur.fetchall())


def set_verification(user_id, status):
    with get_cursor() as cur:
        cur.execute("SELECT Email FROM Users WHERE User_ID = %s AND User_Type IN ('RESTAURANT', 'CHARITY')", (user_id,))
        row = cur.fetchone()
        if row is None:
            raise HTTPException(404, "المنشأة غير موجودة")
        cur.execute("UPDATE Users SET Verification_Status = %s WHERE User_ID = %s", (status, user_id))
        message = "تم توثيق حسابك، يمكنك الآن تسجيل الدخول" if status == "APPROVED" else "عذراً، تم رفض طلب التوثيق"
        notify(cur, user_id, "VERIFICATION", message)
    # they can't sign in before approval, so the email is how they find out
    email.send(row["Email"], "حالة طلب التوثيق - حفظ النعمة", message)
    return {"user_id": user_id, "verification_status": status}


@router.post("/verifications/{user_id}/approve")
def approve(user_id: int, admin=Depends(require("ADMIN"))):
    return set_verification(user_id, "APPROVED")


@router.post("/verifications/{user_id}/reject")
def reject(user_id: int, admin=Depends(require("ADMIN"))):
    return set_verification(user_id, "REJECTED")


@router.get("/users")
def users(user_type: Optional[Literal["RESTAURANT", "CHARITY", "INDIVIDUAL", "ADMIN"]] = None, admin=Depends(require("ADMIN"))):
    with get_cursor() as cur:
        if user_type:
            cur.execute(USER_SQL + " WHERE u.User_Type = %s ORDER BY u.Created_At DESC", (user_type,))
        else:
            cur.execute(USER_SQL + " ORDER BY u.Created_At DESC")
        return utc_rows(cur.fetchall())


@router.patch("/users/{user_id}")
def update_user(user_id: int, body: UserUpdate, admin=Depends(require("ADMIN"))):
    if user_id == admin["User_ID"]:
        raise HTTPException(400, "لا يمكنك إيقاف حسابك")
    with get_cursor() as cur:
        cur.execute("SELECT 1 FROM Users WHERE User_ID = %s", (user_id,))
        if cur.fetchone() is None:
            raise HTTPException(404, "المستخدم غير موجود")
        cur.execute("UPDATE Users SET Is_Active = %s WHERE User_ID = %s", (body.is_active, user_id))
    return {"user_id": user_id, "is_active": body.is_active}


def meal_totals(cur, where=None, params=()):
    """Counts used by the dashboard tiles and the donation report. `where` narrows the rows (the report passes a date range)."""
    # in MySQL a comparison gives 1 or 0, so SUM(Status = 'DELIVERED') counts the delivered rows
    sql = """SELECT COUNT(*) AS total,
                    COALESCE(SUM(Status = 'DELIVERED'), 0) AS completed,
                    COALESCE(SUM(Status IN ('AVAILABLE', 'RESERVED')), 0) AS pending,
                    COALESCE(SUM(Status = 'EXPIRED'), 0) AS expired,
                    COALESCE(SUM(Quantity_KG), 0) AS total_kg,
                    COALESCE(SUM(CASE WHEN Status = 'DELIVERED' THEN Quantity_KG END), 0) AS rescued_kg
             FROM Meals"""
    if where:
        sql += " WHERE " + where
    cur.execute(sql, params)
    row = cur.fetchone()
    return {
        "total_donations": int(row["total"]),
        "completed_donations": int(row["completed"]),
        "pending_donations": int(row["pending"]),
        "expired_donations": int(row["expired"]),
        "total_kg": round(float(row["total_kg"]), 1),
        "rescued_kg": round(float(row["rescued_kg"]), 1),
    }


@router.get("/analytics")
def analytics(admin=Depends(require("ADMIN"))):
    with get_cursor() as cur:
        expire_old_meals(cur)
        totals = meal_totals(cur)

        # same rule as the queue: restaurants count once their email is confirmed
        cur.execute(
            """SELECT COUNT(*) AS n FROM Users
               WHERE Verification_Status = 'PENDING' AND (User_Type = 'CHARITY' OR Email_Verified)"""
        )
        pending_verifications = cur.fetchone()["n"]

        cur.execute(
            """SELECT COUNT(*) AS n FROM Users
               WHERE User_Type = 'CHARITY' AND Verification_Status = 'APPROVED' AND Is_Active"""
        )
        active_charities = cur.fetchone()["n"]

        # donations per month for the last 6 months (the chart on the dashboard)
        # start at the 1st of this month and step back 5 months (the day before a 1st is in the previous month)
        first_month = utc_now().date().replace(day=1)
        for _ in range(5):
            first_month = (first_month - timedelta(days=1)).replace(day=1)
        cur.execute(
            """SELECT DATE_FORMAT(Created_At, '%%Y-%%m') AS month, COUNT(*) AS n
               FROM Meals WHERE Created_At >= %s GROUP BY month""",
            (first_month,),
        )
        counts = {r["month"]: r["n"] for r in cur.fetchall()}

    monthly = []
    month = first_month
    for _ in range(6):
        key = month.strftime("%Y-%m")
        monthly.append({"month": key, "count": counts.get(key, 0)})
        # +32 days always lands in the next month, then back to its 1st
        month = (month + timedelta(days=32)).replace(day=1)

    totals["active_charities"] = active_charities
    totals["pending_verifications"] = pending_verifications
    totals["monthly"] = monthly
    totals["co2_avoided_kg"] = round(totals["rescued_kg"] * CO2_PER_KG_FOOD, 1)
    return totals


@router.get("/report")
def donation_report(date_from: date, date_to: date, admin=Depends(require("ADMIN"))):
    """Donation report for a date range (both days included, in local time)."""
    if date_to < date_from:
        raise HTTPException(400, "تاريخ النهاية قبل تاريخ البداية")
    with get_cursor() as cur:
        expire_old_meals(cur)
        # Created_At is UTC, the admin picks local calendar days
        totals = meal_totals(
            cur,
            "CONVERT_TZ(Created_At, '+00:00', %s) >= %s AND CONVERT_TZ(Created_At, '+00:00', %s) < %s",
            (config.LOCAL_TZ, date_from, config.LOCAL_TZ, date_to + timedelta(days=1)),
        )
    report = {"date_from": date_from.isoformat(), "date_to": date_to.isoformat()}
    report.update(totals)
    return report


@router.get("/meals")
def all_meals(status: Optional[Literal["AVAILABLE", "RESERVED", "DELIVERED", "EXPIRED"]] = None, admin=Depends(require("ADMIN"))):
    """Every donation in the system, newest first."""
    sql = """SELECT m.*, u.Name AS Donor_Name, u.User_Type AS Donor_Type, r.Name AS Requester_Name
             FROM Meals m
             JOIN Users u ON u.User_ID = m.Owner_User_ID
             LEFT JOIN Orders o ON o.Meal_ID = m.Meal_ID
             LEFT JOIN Users r ON r.User_ID = o.Requester_User_ID"""
    with get_cursor() as cur:
        expire_old_meals(cur)
        if status:
            cur.execute(sql + " WHERE m.Status = %s ORDER BY m.Created_At DESC LIMIT 200", (status,))
        else:
            cur.execute(sql + " ORDER BY m.Created_At DESC LIMIT 200")
        return utc_rows(cur.fetchall())
