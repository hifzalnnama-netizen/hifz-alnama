"""Password hashing (bcrypt), JWT tokens and role checks."""
from datetime import datetime, timedelta, timezone

import bcrypt
import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app import config
from app.db import get_cursor


def hash_password(password):
    # bcrypt only reads the first 72 bytes
    return bcrypt.hashpw(password.encode()[:72], bcrypt.gensalt()).decode()


def check_password(password, password_hash):
    if not password_hash:
        return False
    return bcrypt.checkpw(password.encode()[:72], password_hash.encode())


def create_token(user):
    payload = {
        "sub": str(user["User_ID"]),
        "role": user["User_Type"],
        "exp": datetime.now(timezone.utc) + timedelta(minutes=config.JWT_EXPIRE_MINUTES),
    }
    return jwt.encode(payload, config.JWT_SECRET, algorithm="HS256")


# off, so a missing token gets our Arabic message below instead of FastAPI's English one
bearer = HTTPBearer(auto_error=False)

# who may publish meals and who may request them
DONORS = ("RESTAURANT", "INDIVIDUAL")
RECEIVERS = ("CHARITY", "INDIVIDUAL")


def current_user(creds: HTTPAuthorizationCredentials = Depends(bearer)):
    if creds is None:
        raise HTTPException(401, "سجّل الدخول أولاً")
    try:
        payload = jwt.decode(creds.credentials, config.JWT_SECRET, algorithms=["HS256"])
    except jwt.PyJWTError:
        raise HTTPException(401, "انتهت الجلسة، سجّل الدخول مرة أخرى")

    with get_cursor() as cur:
        cur.execute("SELECT * FROM Users WHERE User_ID = %s", (payload["sub"],))
        user = cur.fetchone()
    if user is None:
        raise HTTPException(401, "انتهت الجلسة، سجّل الدخول مرة أخرى")
    if not user["Is_Active"]:
        raise HTTPException(401, "ACCOUNT_DISABLED")
    return user


def check_can_login(user):
    if not user["Is_Active"]:
        raise HTTPException(403, "ACCOUNT_DISABLED")
    if user["Verification_Status"] != "APPROVED":
        # ACCOUNT_PENDING / ACCOUNT_REJECTED: the app opens the pending screen on this code
        raise HTTPException(403, "ACCOUNT_" + user["Verification_Status"])


def require(*roles):
    """Use as Depends(require("CHARITY")). Also blocks accounts not approved by the admin."""

    def check(user=Depends(current_user)):
        if user["User_Type"] not in roles:
            raise HTTPException(403, "هذه العملية غير متاحة لنوع حسابك")
        check_can_login(user)
        return user

    return check


def charity_location(cur, user):
    """(lat, lng) of a charity's base, or None for other roles."""
    if user["User_Type"] != "CHARITY":
        return None
    cur.execute("SELECT Location_Lat, Location_Lng FROM Charities WHERE User_ID = %s", (user["User_ID"],))
    c = cur.fetchone()
    if c and c["Location_Lat"] is not None:
        return (c["Location_Lat"], c["Location_Lng"])
    return None
