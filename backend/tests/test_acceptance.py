"""Acceptance tests TC-1 .. TC-7 from Table 6.1 of the report, plus a few lifecycle checks."""
import base64
import os
import threading
import time
from datetime import datetime, timedelta, timezone

import jwt

from app import config, db
from app.services import ai
from tests.conftest import ALBAHA, PASSWORD, auth, unique_digits


def test_tc1_restaurant_signup_is_pending(client, admin_token):
    email = f"tc1{unique_digits(6)}@restaurant.sa"
    r = client.post("/api/v1/auth/register/restaurant", json={
        "name": "مطعم", "email": email, "password": PASSWORD, "commercial_register": unique_digits(10),
    })
    assert r.status_code == 201
    assert r.json()["verification_status"] == "PENDING"

    # until the corporate email is confirmed, the login screen sends the restaurant back to the code step
    login = client.post("/api/v1/auth/login", json={"user_type": "RESTAURANT", "identifier": email, "password": PASSWORD})
    assert login.status_code == 403
    assert login.json()["detail"] == "ACCOUNT_EMAIL_UNVERIFIED"

    # the admin sees the request only after the corporate email is confirmed
    def pending_emails():
        res = client.get("/api/v1/admin/verifications", headers=auth(admin_token))
        return [u["Email"] for u in res.json()]

    assert email not in pending_emails()
    assert client.post("/api/v1/auth/verify-email", json={"email": email, "code": "000000"}).status_code == 400
    # a lost code can be sent again
    again = client.post("/api/v1/auth/verify-email/resend", json={"identifier": email}).json()
    assert client.post("/api/v1/auth/verify-email", json={"email": email, "code": again["dev_code"]}).status_code == 200
    assert email in pending_emails()

    # confirmed email, still waiting for the admin
    login = client.post("/api/v1/auth/login", json={"user_type": "RESTAURANT", "identifier": email, "password": PASSWORD})
    assert login.status_code == 403
    assert login.json()["detail"] == "ACCOUNT_PENDING"


def test_tc1_personal_email_is_refused(client):
    r = client.post("/api/v1/auth/register/restaurant", json={
        "name": "مطعم", "email": "someone@gmail.com", "password": PASSWORD, "commercial_register": unique_digits(10),
    })
    assert r.status_code == 400


def test_tc2_ai_scan_returns_category_and_quantity(client, make_restaurant):
    token = make_restaurant()
    fake_jpeg = b"\xff\xd8\xff\xe0" + os.urandom(2000)  # JPEG start bytes + random data: enough for mime_type() and the mock AI
    r = client.post("/api/v1/meals/scan", headers=auth(token), json={"image_base64": base64.b64encode(fake_jpeg).decode()})
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["category"] in ai.CATEGORIES
    assert body["quantity"] > 0
    assert 0 <= body["confidence"] <= 1
    assert body["image_url"].startswith("/uploads/")
    assert client.get(body["image_url"]).status_code == 200


def test_tc2_scan_rejects_non_images(client, make_restaurant):
    token = make_restaurant()
    r = client.post("/api/v1/meals/scan", headers=auth(token), json={"image_base64": base64.b64encode(b"hello").decode()})
    assert r.status_code == 400


def test_tc3_two_charities_reserve_same_meal(client, make_restaurant, make_charity, make_meal):
    meal_id = make_meal(make_restaurant())
    tokens = [make_charity() for _ in range(5)]
    results = []
    start = threading.Barrier(len(tokens))  # every thread waits here, so all 5 requests fire at the same moment

    def reserve(token):
        start.wait()
        results.append(client.post(f"/api/v1/meals/{meal_id}/reserve", headers=auth(token)).status_code)

    threads = [threading.Thread(target=reserve, args=(t,)) for t in tokens]
    for t in threads:
        t.start()
    for t in threads:
        t.join()

    assert sorted(results) == [201, 409, 409, 409, 409]
    with db.get_cursor() as cur:
        cur.execute("SELECT COUNT(*) AS n FROM Orders WHERE Meal_ID = %s", (meal_id,))
        assert cur.fetchone()["n"] == 1


def test_tc3_loser_gets_no_longer_available(client, make_restaurant, make_charity, make_meal):
    meal_id = make_meal(make_restaurant())
    assert client.post(f"/api/v1/meals/{meal_id}/reserve", headers=auth(make_charity())).status_code == 201
    r = client.post(f"/api/v1/meals/{meal_id}/reserve", headers=auth(make_charity()))
    assert r.status_code == 409
    assert r.json()["detail"] == "عذراً، الوجبة لم تعد متاحة"


def test_tc4_route_for_reserved_meal(client, make_restaurant, make_charity, make_meal):
    meal_id = make_meal(make_restaurant(), lat=ALBAHA[0] + 0.02, lng=ALBAHA[1] + 0.02)
    charity = make_charity()
    order_id = client.post(f"/api/v1/meals/{meal_id}/reserve", headers=auth(charity)).json()["order_id"]

    r = client.get(f"/api/v1/orders/{order_id}/route", headers=auth(charity))
    assert r.status_code == 200, r.text
    route = r.json()
    assert route["distance_km"] > 0
    assert len(route["polyline"]) >= 3
    assert route["stops"][0]["order_id"] == order_id


def test_tc4_one_trip_visits_stops_nearest_first(client, make_restaurant, make_charity, make_meal):
    restaurant, charity = make_restaurant(), make_charity()
    far = make_meal(restaurant, lat=ALBAHA[0] + 0.2, lng=ALBAHA[1])
    near = make_meal(restaurant, lat=ALBAHA[0], lng=ALBAHA[1])
    order_ids = {}
    for meal_id in (far, near):
        order_ids[meal_id] = client.post(f"/api/v1/meals/{meal_id}/reserve", headers=auth(charity)).json()["order_id"]
    route = client.get("/api/v1/orders/route", headers=auth(charity)).json()
    # the far meal was reserved first, but the near one must be visited first
    assert [s["order_id"] for s in route["stops"]] == [order_ids[near], order_ids[far]]


def test_tc5_invalid_and_expired_tokens(client):
    assert client.get("/api/v1/auth/me").status_code == 401
    assert client.get("/api/v1/auth/me", headers=auth("not-a-token")).status_code == 401
    expired = jwt.encode(
        {"sub": "1", "role": "ADMIN", "exp": datetime.now(timezone.utc) - timedelta(minutes=1)},
        config.JWT_SECRET, algorithm="HS256",
    )
    r = client.get("/api/v1/admin/analytics", headers=auth(expired))
    assert r.status_code == 401
    assert r.json()["detail"] == "انتهت الجلسة، سجّل الدخول مرة أخرى"


def test_tc5_wrong_role_is_forbidden(client, make_individual):
    assert client.get("/api/v1/admin/analytics", headers=auth(make_individual())).status_code == 403


def test_tc6_core_operations_under_2_seconds(client, make_restaurant, make_charity, make_meal):
    restaurant = make_restaurant()
    charities = [make_charity() for _ in range(10)]
    meal_ids = [make_meal(restaurant) for _ in range(10)]
    timings = []

    def work(token, meal_id):
        t0 = time.perf_counter()
        client.get("/api/v1/meals/nearby", headers=auth(token))
        client.post(f"/api/v1/meals/{meal_id}/reserve", headers=auth(token))
        timings.append(time.perf_counter() - t0)

    threads = [threading.Thread(target=work, args=(c, m)) for c, m in zip(charities, meal_ids)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert max(timings) <= 2.0, timings


def test_tc7_individual_donation_visible_to_charity(client, make_individual, make_charity, make_meal):
    donor = make_individual()
    meal_id = make_meal(donor, title="طبخ منزلي", lat=ALBAHA[0] + 0.01, lng=ALBAHA[1])
    meals = client.get("/api/v1/meals/nearby", headers=auth(make_charity())).json()["meals"]
    found = [m for m in meals if m["Meal_ID"] == meal_id]
    assert found and found[0]["Status"] == "AVAILABLE"
    assert found[0]["Donor_Type"] == "INDIVIDUAL"
    assert found[0]["Description"] == "وصف اختبار"


def test_nearby_is_sorted_and_filtered(client, make_restaurant, make_charity, make_meal):
    restaurant, charity = make_restaurant(), make_charity()
    make_meal(restaurant, title="بعيد", lat=ALBAHA[0] + 0.1, lng=ALBAHA[1], category="SWEETS", kg=9)
    make_meal(restaurant, title="قريب", lat=ALBAHA[0] - 0.01, lng=ALBAHA[1] - 0.01, category="SWEETS", kg=9)
    meals = client.get("/api/v1/meals/nearby", headers=auth(charity), params={"category": "SWEETS", "min_qty": 8}).json()["meals"]
    distances = [m["Distance_KM"] for m in meals]
    assert distances == sorted(distances)
    assert [m["Title"] for m in meals][:2] == ["قريب", "بعيد"]
    assert all(m["AI_Category"] == "SWEETS" and m["Quantity_KG"] >= 8 for m in meals)


def test_expired_meals_are_hidden(client, make_restaurant, make_charity, make_meal):
    meal_id = make_meal(make_restaurant())
    with db.get_cursor() as cur:
        cur.execute("UPDATE Meals SET Expiry_Time = UTC_TIMESTAMP() - INTERVAL 1 MINUTE WHERE Meal_ID = %s", (meal_id,))
    charity = make_charity()
    meals = client.get("/api/v1/meals/nearby", headers=auth(charity)).json()["meals"]
    assert meal_id not in [m["Meal_ID"] for m in meals]
    assert client.post(f"/api/v1/meals/{meal_id}/reserve", headers=auth(charity)).status_code == 409
    assert client.get(f"/api/v1/meals/{meal_id}", headers=auth(charity)).json()["Status"] == "EXPIRED"


def test_full_delivery_flow_with_notifications_and_rating(client, make_restaurant, make_charity, make_meal, admin_token):
    restaurant, charity = make_restaurant(), make_charity()
    meal_id = make_meal(restaurant, kg=5)
    order_id = client.post(f"/api/v1/meals/{meal_id}/reserve", headers=auth(charity)).json()["order_id"]

    notes = client.get("/api/v1/notifications", headers=auth(restaurant)).json()
    assert notes["items"][0]["Type"] == "RESERVED"  # the restaurant is told as soon as its meal is reserved (FR-4)

    r = client.patch(f"/api/v1/orders/{order_id}", headers=auth(charity), json={"assigned_driver": "خالد", "logistics_status": "EN_ROUTE"})
    assert r.json()["Logistics_Status"] == "EN_ROUTE"
    assert client.patch(f"/api/v1/orders/{order_id}", headers=auth(restaurant), json={"logistics_status": "DELIVERED"}).status_code == 403

    r = client.patch(f"/api/v1/orders/{order_id}", headers=auth(charity), json={"logistics_status": "DELIVERED"})
    assert r.json()["Logistics_Status"] == "DELIVERED"
    assert client.get(f"/api/v1/meals/{meal_id}", headers=auth(charity)).json()["Status"] == "DELIVERED"
    assert client.patch(f"/api/v1/orders/{order_id}", headers=auth(charity), json={"logistics_status": "EN_ROUTE"}).status_code == 400

    assert client.post(f"/api/v1/orders/{order_id}/rating", headers=auth(charity), json={"score": 4}).status_code == 201
    me = client.get("/api/v1/auth/me", headers=auth(restaurant)).json()
    assert me["restaurant"]["Rating"] == 4

    stats = client.get("/api/v1/admin/analytics", headers=auth(admin_token)).json()
    assert stats["completed_donations"] >= 1 and stats["rescued_kg"] >= 5


def test_otp_wrong_code_and_password_reset(client):
    phone = "05" + unique_digits(8)
    code = client.post("/api/v1/auth/register/individual", json={"name": "فرد", "phone": phone}).json()["dev_code"]
    wrong = "000000" if code != "000000" else "111111"  # any code that is not the real one
    assert client.post("/api/v1/auth/otp/verify", json={"phone": phone, "code": wrong}).status_code == 400
    assert client.post("/api/v1/auth/otp/verify", json={"phone": phone, "code": code}).status_code == 200
    # a used code cannot be used again
    assert client.post("/api/v1/auth/otp/verify", json={"phone": phone, "code": code}).status_code == 400

    reset = client.post("/api/v1/auth/password/forgot", json={"identifier": phone}).json()["dev_code"]
    assert client.post("/api/v1/auth/password/reset", json={"identifier": phone, "code": reset, "new_password": "New@12345"}).status_code == 200
    login = client.post("/api/v1/auth/login", json={"user_type": "INDIVIDUAL", "identifier": phone, "password": "New@12345"})
    assert login.status_code == 200


def test_donor_can_withdraw_an_available_meal(client, make_restaurant, make_charity, make_meal):
    restaurant, charity = make_restaurant(), make_charity()
    free, taken = make_meal(restaurant), make_meal(restaurant)
    client.post(f"/api/v1/meals/{taken}/reserve", headers=auth(charity))
    assert client.delete(f"/api/v1/meals/{free}", headers=auth(restaurant)).status_code == 200
    assert client.delete(f"/api/v1/meals/{taken}", headers=auth(restaurant)).status_code == 409
    assert client.get(f"/api/v1/meals/{free}", headers=auth(restaurant)).status_code == 404


def test_phone_is_the_same_account_with_or_without_966(client):
    phone = "05" + unique_digits(8)
    client.post("/api/v1/auth/register/individual", json={"name": "فرد", "phone": "+966" + phone[1:]})
    assert client.post("/api/v1/auth/otp/request", json={"phone": phone}).status_code == 200
    assert client.post("/api/v1/auth/register/individual", json={"name": "فرد", "phone": phone}).status_code == 409


def test_individual_request_limit_and_cancel(client, make_restaurant, make_individual, make_meal):
    restaurant, person = make_restaurant(), make_individual()
    meals = [make_meal(restaurant) for _ in range(3)]
    first = client.post(f"/api/v1/meals/{meals[0]}/reserve", headers=auth(person))
    second = client.post(f"/api/v1/meals/{meals[1]}/reserve", headers=auth(person))
    third = client.post(f"/api/v1/meals/{meals[2]}/reserve", headers=auth(person))
    assert first.status_code == 201 and second.status_code == 201
    assert third.status_code == 400  # an individual may have only 2 open requests

    # cancelling gives the meal back and frees a slot
    assert client.delete(f"/api/v1/orders/{first.json()['order_id']}", headers=auth(person)).status_code == 200
    assert client.get(f"/api/v1/meals/{meals[0]}", headers=auth(person)).json()["Status"] == "AVAILABLE"
    assert client.post(f"/api/v1/meals/{meals[2]}/reserve", headers=auth(person)).status_code == 201


def test_admin_reject_blocks_login(client, admin_token):
    license_number = "CH-" + unique_digits(8)
    r = client.post("/api/v1/auth/register/charity", json={
        "name": "جمعية", "license_number": license_number, "authorized_person": "مسؤول",
        "phone": "05" + unique_digits(8), "password": PASSWORD, "lat": ALBAHA[0], "lng": ALBAHA[1],
    })
    pending = client.get("/api/v1/admin/verifications", headers=auth(admin_token)).json()
    assert r.json()["id"] in [u["User_ID"] for u in pending]
    client.post(f"/api/v1/admin/verifications/{r.json()['id']}/reject", headers=auth(admin_token))
    login = client.post("/api/v1/auth/login", json={"user_type": "CHARITY", "identifier": license_number, "password": PASSWORD})
    assert login.json()["detail"] == "ACCOUNT_REJECTED"


def test_restaurant_can_sign_in_with_cr_number(client, admin_token):
    cr = unique_digits(10)
    r = client.post("/api/v1/auth/register/restaurant", json={
        "name": "مطعم", "email": f"cr{cr}@restaurant.sa", "password": PASSWORD, "commercial_register": cr,
    })
    client.post("/api/v1/auth/verify-email", json={"email": f"cr{cr}@restaurant.sa", "code": r.json()["dev_code"]})
    client.post(f"/api/v1/admin/verifications/{r.json()['id']}/approve", headers=auth(admin_token))
    login = client.post("/api/v1/auth/login", json={"user_type": "RESTAURANT", "identifier": cr, "password": PASSWORD})
    assert login.status_code == 200


def test_admin_dashboard_report_and_donations(client, admin_token, make_restaurant, make_meal):
    meal_id = make_meal(make_restaurant(), kg=7)
    stats = client.get("/api/v1/admin/analytics", headers=auth(admin_token)).json()
    assert stats["total_donations"] >= 1
    assert len(stats["monthly"]) == 6 and stats["monthly"][-1]["count"] >= 1
    assert "active_charities" in stats

    today = datetime.now(timezone.utc).date().isoformat()
    report = client.get("/api/v1/admin/report", headers=auth(admin_token), params={"date_from": today, "date_to": today}).json()
    assert report["total_donations"] >= 1 and report["total_kg"] >= 7

    meals = client.get("/api/v1/admin/meals", headers=auth(admin_token), params={"status": "AVAILABLE"}).json()
    assert meal_id in [m["Meal_ID"] for m in meals]
