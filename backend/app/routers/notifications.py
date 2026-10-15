"""Notifications for the signed-in user (FR-11). The app polls this endpoint."""
from fastapi import APIRouter, Depends

from app.db import get_cursor, utc_rows
from app.security import current_user

router = APIRouter(prefix="/notifications", tags=["notifications"])


@router.get("")
def my_notifications(after_id: int = 0, user=Depends(current_user)):
    with get_cursor() as cur:
        cur.execute(
            "SELECT * FROM Notifications WHERE User_ID = %s AND Notification_ID > %s ORDER BY Notification_ID DESC LIMIT 50",
            (user["User_ID"], after_id),
        )
        items = utc_rows(cur.fetchall())
        cur.execute("SELECT COUNT(*) AS n FROM Notifications WHERE User_ID = %s AND Is_Read = FALSE", (user["User_ID"],))
        unread = cur.fetchone()["n"]
    return {"unread": unread, "items": items}


@router.post("/read-all")
def mark_all_read(user=Depends(current_user)):
    with get_cursor() as cur:
        cur.execute("UPDATE Notifications SET Is_Read = TRUE WHERE User_ID = %s", (user["User_ID"],))
    return {"message": "ok"}
