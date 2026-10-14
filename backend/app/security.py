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


bearer = HTTPBearer(auto_error=False)


def current_user(creds: HTTPAuthorizationCredentials = Depends(bearer)):
    if creds is None:
        raise HTTPException(401, "Missing token")
    try:
        payload = jwt.decode(creds.credentials, config.JWT_SECRET, algorithms=["HS256"])
    except jwt.PyJWTError:
        raise HTTPException(401, "Invalid or expired token")

    with get_cursor() as cur:
        cur.execute("SELECT * FROM Users WHERE User_ID = %s", (payload["sub"],))
        user = cur.fetchone()
    if user is None or not user["Is_Active"]:
        raise HTTPException(401, "Invalid or expired token")
    return user


def require(*roles):
    """Use as Depends(require("CHARITY")). Also blocks accounts not approved by the admin."""

    def check(user=Depends(current_user)):
        if user["User_Type"] not in roles:
            raise HTTPException(403, "Not allowed for this account type")
        if user["Verification_Status"] != "APPROVED":
            raise HTTPException(403, "ACCOUNT_" + user["Verification_Status"])
        return user

    return check
