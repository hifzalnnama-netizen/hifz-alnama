"""Notification service (FR-4, FR-11).

Notifications are saved in the database and the app checks for new ones every few seconds.
Uses the caller's cursor so the notification is part of the same transaction.
"""


def notify(cur, user_id, type_, message):
    cur.execute(
        "INSERT INTO Notifications (User_ID, Type, Message) VALUES (%s, %s, %s)",
        (user_id, type_, message[:255]),
    )
