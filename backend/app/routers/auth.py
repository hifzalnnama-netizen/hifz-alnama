"""Auth & authorization service: registration, login, OTP, Google/Apple, password reset."""
import hashlib
import logging
import secrets
from datetime import timedelta
from typing import Literal, Optional

import httpx
import jwt
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, EmailStr, Field

from app import config
from app.db import get_cursor, utc_row, utc_now
from app.security import check_can_login, check_password, create_token, current_user, hash_password
from app.services import email

router = APIRouter(prefix="/auth", tags=["auth"])
log = logging.getLogger("auth")

# FR-1 asks for a corporate email, so personal mail providers are refused
FREE_EMAIL_DOMAINS = {"gmail.com", "hotmail.com", "outlook.com", "yahoo.com", "icloud.com", "live.com"}

PHONE_PATTERN = r"^\+?[0-9]{9,15}$"
MAX_CODE_ATTEMPTS = 5  # wrong tries before a code is thrown away


class RestaurantSignup(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    email: EmailStr
    password: str = Field(min_length=8, max_length=64)
    commercial_register: str = Field(pattern=r"^[0-9]{10}$")
    phone: Optional[str] = Field(default=None, pattern=PHONE_PATTERN)
    lat: Optional[float] = None
    lng: Optional[float] = None


class CharitySignup(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    license_number: str = Field(min_length=3, max_length=30)
    authorized_person: str = Field(min_length=2, max_length=120)
    phone: str = Field(pattern=PHONE_PATTERN)
    email: Optional[EmailStr] = None
    password: str = Field(min_length=8, max_length=64)
    lat: float
    lng: float
    coverage_radius_km: float = Field(default=25, gt=0, le=200)


class IndividualSignup(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    phone: str = Field(pattern=PHONE_PATTERN)
    email: Optional[EmailStr] = None
    password: Optional[str] = Field(default=None, min_length=8, max_length=64)


class ResendEmailCode(BaseModel):
    identifier: str  # the restaurant's email or CR number


class Login(BaseModel):
    user_type: Literal["RESTAURANT", "CHARITY", "INDIVIDUAL", "ADMIN"]
    identifier: str  # email, license number or phone, depending on user_type
    password: str


class OtpRequest(BaseModel):
    phone: str


class OtpVerify(BaseModel):
    phone: str
    code: str


class EmailVerify(BaseModel):
    email: EmailStr
    code: str


class OAuthToken(BaseModel):
    id_token: str
    name: Optional[str] = None  # Apple only sends the name on the very first sign-in


class ForgotPassword(BaseModel):
    identifier: str


class ResetPassword(BaseModel):
    identifier: str
    code: str
    new_password: str = Field(min_length=8, max_length=64)


def clean_phone(text):
    """One spelling for every Saudi number: 0501234567, +966501234567 and 00966501234567 are the same account."""
    text = text.strip().replace(" ", "")
    if text.startswith("+966"):
        text = "0" + text[4:]
    elif text.startswith("00966"):
        text = "0" + text[5:]
    return text


def public_user(user):
    return {
        "id": user["User_ID"],
        "name": user["Name"],
        "email": user["Email"],
        "phone": user["Phone"],
        "user_type": user["User_Type"],
        "verification_status": user["Verification_Status"],
    }


def login_response(user):
    return {"access_token": create_token(user), "token_type": "bearer", "user": public_user(user)}


def check_unique(cur, email=None, phone=None):
    if email:
        cur.execute("SELECT 1 FROM Users WHERE Email = %s", (email,))
        if cur.fetchone():
            raise HTTPException(409, "البريد الإلكتروني مسجل مسبقاً")
    if phone:
        cur.execute("SELECT 1 FROM Users WHERE Phone = %s", (phone,))
        if cur.fetchone():
            raise HTTPException(409, "رقم الجوال مسجل مسبقاً")


def find_user(cur, identifier):
    """Finds a user by email, phone, CR number or charity license number."""
    cur.execute(
        """SELECT u.* FROM Users u
           LEFT JOIN Restaurants r ON r.User_ID = u.User_ID
           LEFT JOIN Charities c ON c.User_ID = u.User_ID
           WHERE u.Email = %s OR u.Phone = %s OR r.Commercial_Register = %s OR c.License_Number = %s
           LIMIT 1""",
        (identifier, clean_phone(identifier), identifier, identifier),
    )
    return cur.fetchone()


def send_code(cur, user, purpose):
    """Creates a 6 digit code and emails it when the user has an email and SMTP is set up.
    SMS is not connected yet, so in DEV_MODE the code is also returned to the app and logged."""
    code = f"{secrets.randbelow(1_000_000):06d}"  # padded with zeros so it is always 6 digits
    cur.execute("UPDATE Otp_Codes SET Used = TRUE WHERE User_ID = %s AND Purpose = %s", (user["User_ID"], purpose))
    cur.execute(
        "INSERT INTO Otp_Codes (User_ID, Purpose, Code_Hash, Expires_At) VALUES (%s, %s, %s, %s)",
        (user["User_ID"], purpose, hashlib.sha256(code.encode()).hexdigest(), utc_now() + timedelta(minutes=5)),
    )
    if config.DEV_MODE:
        log.info("%s code for user %s: %s", purpose, user["User_ID"], code)
    email.send_code(user["Email"], code, purpose)
    return code


def use_code(cur, user, purpose, code):
    """Checks the code the user typed and marks it used. A code stops working after 5 minutes or 5 wrong tries."""
    # FOR UPDATE: two requests with the same code wait for each other, so a code can never be used twice
    cur.execute(
        """SELECT * FROM Otp_Codes WHERE User_ID = %s AND Purpose = %s AND Used = FALSE
           ORDER BY Otp_ID DESC LIMIT 1 FOR UPDATE""",
        (user["User_ID"], purpose),
    )
    otp = cur.fetchone()
    if otp is None or otp["Expires_At"] < utc_now() or otp["Attempts"] >= MAX_CODE_ATTEMPTS:
        raise HTTPException(400, "انتهت صلاحية الرمز، اطلب رمزاً جديداً")
    if hashlib.sha256(code.strip().encode()).hexdigest() != otp["Code_Hash"]:
        cur.execute("UPDATE Otp_Codes SET Attempts = Attempts + 1 WHERE Otp_ID = %s", (otp["Otp_ID"],))
        # raising would roll back the attempt counter, so we commit it first
        cur.connection.commit()
        raise HTTPException(400, "الرمز غير صحيح")
    cur.execute("UPDATE Otp_Codes SET Used = TRUE WHERE Otp_ID = %s", (otp["Otp_ID"],))


def with_dev_code(result, code):
    if config.DEV_MODE:
        result["dev_code"] = code
    return result


@router.post("/register/restaurant", status_code=201)
def register_restaurant(body: RestaurantSignup):
    if body.email.split("@")[1].lower() in FREE_EMAIL_DOMAINS:
        raise HTTPException(400, "يرجى استخدام البريد الإلكتروني الرسمي للمنشأة")
    phone = clean_phone(body.phone) if body.phone else None
    with get_cursor() as cur:
        check_unique(cur, body.email, phone)
        cur.execute("SELECT 1 FROM Restaurants WHERE Commercial_Register = %s", (body.commercial_register,))
        if cur.fetchone():
            raise HTTPException(409, "رقم السجل التجاري مسجل مسبقاً")
        cur.execute(
            """INSERT INTO Users (Name, Email, Phone, Password_Hash, User_Type, Verification_Status)
               VALUES (%s, %s, %s, %s, 'RESTAURANT', 'PENDING')""",
            (body.name, body.email, phone, hash_password(body.password)),
        )
        user_id = cur.lastrowid
        cur.execute(
            "INSERT INTO Restaurants (User_ID, Commercial_Register, Location_Lat, Location_Lng) VALUES (%s, %s, %s, %s)",
            (user_id, body.commercial_register, body.lat, body.lng),
        )
        cur.execute("SELECT * FROM Users WHERE User_ID = %s", (user_id,))
        user = cur.fetchone()
        # FR-1: the restaurant proves it owns the corporate email before the admin sees the request
        code = send_code(cur, user, "VERIFY")
    return with_dev_code({"id": user_id, "verification_status": "PENDING"}, code)


@router.post("/verify-email/resend")
def resend_email_code(body: ResendEmailCode):
    """A restaurant whose first code expired asks for a new one (by email or CR number)."""
    with get_cursor() as cur:
        user = find_user(cur, body.identifier.strip())
        if user is None or user["User_Type"] != "RESTAURANT" or user["Email_Verified"]:
            raise HTTPException(400, "لا يوجد حساب مطعم بانتظار تأكيد البريد بهذه البيانات")
        code = send_code(cur, user, "VERIFY")
    return with_dev_code({"email": user["Email"]}, code)


@router.post("/verify-email")
def verify_email(body: EmailVerify):
    with get_cursor() as cur:
        cur.execute("SELECT * FROM Users WHERE Email = %s AND User_Type = 'RESTAURANT'", (body.email,))
        user = cur.fetchone()
        if user is None:
            raise HTTPException(400, "الرمز غير صحيح")
        use_code(cur, user, "VERIFY", body.code)
        cur.execute("UPDATE Users SET Email_Verified = TRUE WHERE User_ID = %s", (user["User_ID"],))
    return {"verification_status": user["Verification_Status"]}


@router.post("/register/charity", status_code=201)
def register_charity(body: CharitySignup):
    phone = clean_phone(body.phone)
    with get_cursor() as cur:
        check_unique(cur, body.email, phone)
        cur.execute("SELECT 1 FROM Charities WHERE License_Number = %s", (body.license_number,))
        if cur.fetchone():
            raise HTTPException(409, "رقم الترخيص مسجل مسبقاً")
        cur.execute(
            """INSERT INTO Users (Name, Email, Phone, Password_Hash, User_Type, Verification_Status)
               VALUES (%s, %s, %s, %s, 'CHARITY', 'PENDING')""",
            (body.name, body.email, phone, hash_password(body.password)),
        )
        user_id = cur.lastrowid
        cur.execute(
            """INSERT INTO Charities (User_ID, License_Number, Authorized_Person, Location_Lat, Location_Lng, Coverage_Radius_KM)
               VALUES (%s, %s, %s, %s, %s, %s)""",
            (user_id, body.license_number, body.authorized_person, body.lat, body.lng, body.coverage_radius_km),
        )
    return {"id": user_id, "verification_status": "PENDING"}


@router.post("/register/individual", status_code=201)
def register_individual(body: IndividualSignup):
    phone = clean_phone(body.phone)
    with get_cursor() as cur:
        check_unique(cur, body.email, phone)
        password_hash = hash_password(body.password) if body.password else None
        cur.execute(
            "INSERT INTO Users (Name, Email, Phone, Password_Hash, User_Type) VALUES (%s, %s, %s, %s, 'INDIVIDUAL')",
            (body.name, body.email, phone, password_hash),
        )
        cur.execute("SELECT * FROM Users WHERE User_ID = %s", (cur.lastrowid,))
        user = cur.fetchone()
        # the phone is confirmed with an OTP right after sign-up
        code = send_code(cur, user, "LOGIN")
    return with_dev_code({"id": user["User_ID"]}, code)


@router.post("/login")
def login(body: Login):
    identifier = body.identifier.strip()
    with get_cursor() as cur:
        if body.user_type == "CHARITY":
            cur.execute(
                "SELECT u.* FROM Users u JOIN Charities c ON c.User_ID = u.User_ID WHERE c.License_Number = %s",
                (identifier,),
            )
        elif body.user_type == "INDIVIDUAL":
            cur.execute(
                "SELECT * FROM Users WHERE (Phone = %s OR Email = %s) AND User_Type = 'INDIVIDUAL'",
                (clean_phone(identifier), identifier),
            )
        elif body.user_type == "RESTAURANT":
            # Figure 5.4 says "username / corporate email": the CR number works as the username
            cur.execute(
                """SELECT u.* FROM Users u JOIN Restaurants r ON r.User_ID = u.User_ID
                   WHERE u.Email = %s OR r.Commercial_Register = %s""",
                (identifier, identifier),
            )
        else:
            cur.execute("SELECT * FROM Users WHERE Email = %s AND User_Type = 'ADMIN'", (identifier,))
        user = cur.fetchone()

    if user is not None and user["Password_Hash"] is None:
        raise HTTPException(400, "هذا الحساب يدخل برمز التحقق، اترك كلمة المرور فارغة")
    if user is None or not check_password(body.password, user["Password_Hash"]):
        raise HTTPException(401, "بيانات الدخول غير صحيحة")
    if user["User_Type"] == "RESTAURANT" and not user["Email_Verified"]:
        # the app sends the restaurant back to the email-code screen on this code
        raise HTTPException(403, "ACCOUNT_EMAIL_UNVERIFIED")
    check_can_login(user)
    return login_response(user)


@router.post("/otp/request")
def otp_request(body: OtpRequest):
    with get_cursor() as cur:
        cur.execute("SELECT * FROM Users WHERE Phone = %s AND User_Type = 'INDIVIDUAL'", (clean_phone(body.phone),))
        user = cur.fetchone()
        if user is None:
            raise HTTPException(404, "لا يوجد حساب بهذا الرقم، أنشئ حساباً أولاً")
        code = send_code(cur, user, "LOGIN")
    return with_dev_code({}, code)


@router.post("/otp/verify")
def otp_verify(body: OtpVerify):
    with get_cursor() as cur:
        cur.execute("SELECT * FROM Users WHERE Phone = %s AND User_Type = 'INDIVIDUAL'", (clean_phone(body.phone),))
        user = cur.fetchone()
        if user is None:
            raise HTTPException(400, "الرمز غير صحيح")
        use_code(cur, user, "LOGIN", body.code)
    check_can_login(user)
    return login_response(user)


def oauth_user(provider, uid, email, email_verified, name):
    """Finds or creates the individual account linked to a Google/Apple identity."""
    with get_cursor() as cur:
        cur.execute(
            "SELECT u.* FROM Users u JOIN Auth_Providers a ON a.User_ID = u.User_ID WHERE a.Provider = %s AND a.Provider_UID = %s",
            (provider, uid),
        )
        user = cur.fetchone()
        # only a verified email may be linked to an existing account
        if user is None and email and email_verified:
            cur.execute("SELECT * FROM Users WHERE Email = %s", (email,))
            user = cur.fetchone()
            if user is not None and user["User_Type"] != "INDIVIDUAL":
                raise HTTPException(409, "هذا البريد مسجل لحساب من نوع آخر")
        if user is None:
            if not name:
                # no name from the provider: use the part of the email before @
                name = (email or "User").split("@")[0]
            if not email_verified:
                email = None
            cur.execute(
                "INSERT INTO Users (Name, Email, User_Type) VALUES (%s, %s, 'INDIVIDUAL')",
                (name, email),
            )
            cur.execute("SELECT * FROM Users WHERE User_ID = %s", (cur.lastrowid,))
            user = cur.fetchone()
        cur.execute(
            "INSERT IGNORE INTO Auth_Providers (User_ID, Provider, Provider_UID) VALUES (%s, %s, %s)",
            (user["User_ID"], provider, uid),
        )
    check_can_login(user)
    return login_response(user)


@router.post("/oauth/google")
def oauth_google(body: OAuthToken):
    if not config.GOOGLE_CLIENT_IDS:
        raise HTTPException(501, "الدخول عبر Google غير مفعّل على الخادم بعد")
    res = httpx.get("https://oauth2.googleapis.com/tokeninfo", params={"id_token": body.id_token}, timeout=10)
    info = res.json() if res.status_code == 200 else {}
    if info.get("aud") not in config.GOOGLE_CLIENT_IDS:
        raise HTTPException(401, "رمز Google غير صالح")
    # tokeninfo returns every field as text, so email_verified is the string "true"
    verified = str(info.get("email_verified")).lower() == "true"
    return oauth_user("GOOGLE", info["sub"], info.get("email"), verified, body.name or info.get("name"))


@router.post("/oauth/apple")
def oauth_apple(body: OAuthToken):
    if not config.APPLE_CLIENT_IDS:
        raise HTTPException(501, "الدخول عبر Apple غير مفعّل على الخادم بعد")
    try:
        key = jwt.PyJWKClient("https://appleid.apple.com/auth/keys").get_signing_key_from_jwt(body.id_token)
        info = jwt.decode(
            body.id_token, key.key, algorithms=["RS256"],
            audience=config.APPLE_CLIENT_IDS, issuer="https://appleid.apple.com",
        )
    except jwt.PyJWTError:
        raise HTTPException(401, "رمز Apple غير صالح")
    # Apple sends email_verified as true or as the text "true"; str() handles both
    verified = str(info.get("email_verified")).lower() == "true"
    return oauth_user("APPLE", info["sub"], info.get("email"), verified, body.name)


@router.post("/password/forgot")
def forgot_password(body: ForgotPassword):
    # always 200, so nobody can probe which accounts exist
    result = {}
    with get_cursor() as cur:
        user = find_user(cur, body.identifier.strip())
        if user is not None:
            code = send_code(cur, user, "RESET")
            result = with_dev_code(result, code)
    return result


@router.post("/password/reset")
def reset_password(body: ResetPassword):
    with get_cursor() as cur:
        user = find_user(cur, body.identifier.strip())
        if user is None:
            raise HTTPException(400, "الرمز غير صحيح")
        use_code(cur, user, "RESET", body.code)
        cur.execute("UPDATE Users SET Password_Hash = %s WHERE User_ID = %s", (hash_password(body.new_password), user["User_ID"]))
    return {}


@router.get("/me")
def me(user=Depends(current_user)):
    result = public_user(user)
    with get_cursor() as cur:
        if user["User_Type"] == "RESTAURANT":
            cur.execute("SELECT * FROM Restaurants WHERE User_ID = %s", (user["User_ID"],))
            result["restaurant"] = utc_row(cur.fetchone())
        elif user["User_Type"] == "CHARITY":
            cur.execute("SELECT * FROM Charities WHERE User_ID = %s", (user["User_ID"],))
            result["charity"] = utc_row(cur.fetchone())
    return result
