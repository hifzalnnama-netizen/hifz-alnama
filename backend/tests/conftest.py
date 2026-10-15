import os
import uuid
from datetime import datetime, timedelta, timezone

os.environ["DB_NAME"] = os.getenv("TEST_DB_NAME", "hifz_test")
os.environ["SEED_DEMO"] = "false"
os.environ["AI_MODE"] = "mock"
os.environ["DEV_MODE"] = "true"
os.environ["GOOGLE_MAPS_API_KEY"] = ""
os.environ["SMTP_HOST"] = ""  
import pytest  
from fastapi.testclient import TestClient  

from app import config, db  
from app.main import app  
from app.seed import ALBAHA  

TABLES = ["Ratings", "Notifications", "Otp_Codes", "Orders", "Meals", "Auth_Providers", "Restaurants", "Charities", "Users"]
PASSWORD = "Test@12345"


@pytest.fixture(scope="session")
def client():
    db.wait_for_db()
    conn = db.connect()
    # start from empty tables; the app creates them again on startup (apply_schema)
    with conn.cursor() as cur:
        cur.execute("SET FOREIGN_KEY_CHECKS = 0")  # so the tables can be dropped in any order
        for table in TABLES:
            cur.execute(f"DROP TABLE IF EXISTS {table}")
        cur.execute("SET FOREIGN_KEY_CHECKS = 1")
    conn.commit()
    conn.close()
    with TestClient(app) as c:
        yield c


def auth(token):
    return {"Authorization": f"Bearer {token}"}


def unique_digits(n):
    # n random digits, so every test gets a fresh phone / CR / license number
    return str(uuid.uuid4().int)[:n]


@pytest.fixture
def admin_token(client):
    r = client.post("/api/v1/auth/login", json={"user_type": "ADMIN", "identifier": config.ADMIN_EMAIL, "password": config.ADMIN_PASSWORD})
    assert r.status_code == 200, r.text
    return r.json()["access_token"]


@pytest.fixture
def make_restaurant(client, admin_token):
    def make():
        email = f"r{unique_digits(8)}@restaurant.sa"
        r = client.post("/api/v1/auth/register/restaurant", json={
            "name": "مطعم اختبار", "email": email, "password": PASSWORD,
            "commercial_register": unique_digits(10), "lat": ALBAHA[0], "lng": ALBAHA[1],
        })
        assert r.status_code == 201, r.text
        client.post("/api/v1/auth/verify-email", json={"email": email, "code": r.json()["dev_code"]})
        client.post(f"/api/v1/admin/verifications/{r.json()['id']}/approve", headers=auth(admin_token))
        login = client.post("/api/v1/auth/login", json={"user_type": "RESTAURANT", "identifier": email, "password": PASSWORD})
        assert login.status_code == 200, login.text
        return login.json()["access_token"]
    return make


@pytest.fixture
def make_charity(client, admin_token):
    def make():
        license_number = "CH-" + unique_digits(8)
        r = client.post("/api/v1/auth/register/charity", json={
            "name": "جمعية اختبار", "license_number": license_number, "authorized_person": "مسؤول",
            "phone": "05" + unique_digits(8), "password": PASSWORD,
            "lat": ALBAHA[0] - 0.01, "lng": ALBAHA[1] - 0.01, "coverage_radius_km": 30,
        })
        assert r.status_code == 201, r.text
        client.post(f"/api/v1/admin/verifications/{r.json()['id']}/approve", headers=auth(admin_token))
        login = client.post("/api/v1/auth/login", json={"user_type": "CHARITY", "identifier": license_number, "password": PASSWORD})
        assert login.status_code == 200, login.text
        return login.json()["access_token"]
    return make


@pytest.fixture
def make_individual(client):
    def make():
        phone = "05" + unique_digits(8)
        r = client.post("/api/v1/auth/register/individual", json={"name": "فرد اختبار", "phone": phone})
        assert r.status_code == 201, r.text
        v = client.post("/api/v1/auth/otp/verify", json={"phone": phone, "code": r.json()["dev_code"]})
        assert v.status_code == 200, v.text
        return v.json()["access_token"]
    return make


@pytest.fixture
def make_meal(client):
    def make(token, title="وجبة اختبار", kg=4.0, lat=ALBAHA[0], lng=ALBAHA[1], hours=3, category="COOKED_MEALS"):
        expiry = (datetime.now(timezone.utc) + timedelta(hours=hours)).isoformat()
        r = client.post("/api/v1/meals/commit", headers=auth(token), json={
            "title": title, "description": "وصف اختبار", "category": category, "quantity_kg": kg, "expiry_time": expiry, "lat": lat, "lng": lng,
        })
        assert r.status_code == 201, r.text
        return r.json()["meal_id"]
    return make
