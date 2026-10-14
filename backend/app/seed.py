"""Creates the admin account and, if SEED_DEMO is on, demo accounts and meals around Al-Baha.

Demo logins (test data only):
  restaurant  demo@albaha-restaurant.sa / Demo@12345
  charity     license CH-1001 / Demo@12345
  individual  0500000001 / Demo@12345
Two more institutions wait in the admin verification queue:
  restaurant  pending@albaha-bakery.sa / Demo@12345  (CR 5800000002)
  charity     license CH-2002 / Demo@12345
"""
from datetime import timedelta

from app import config
from app.db import get_cursor, utc_now
from app.security import hash_password

DEMO_PASSWORD = "Demo@12345"
ALBAHA = (20.0129, 41.4677)


def seed():
    with get_cursor() as cur:
        cur.execute("SELECT 1 FROM Users WHERE Email = %s", (config.ADMIN_EMAIL,))
        if cur.fetchone() is None:
            cur.execute(
                "INSERT INTO Users (Name, Email, Password_Hash, User_Type) VALUES ('مدير النظام', %s, %s, 'ADMIN')",
                (config.ADMIN_EMAIL, hash_password(config.ADMIN_PASSWORD)),
            )

        if not config.SEED_DEMO:
            return
        seed_pending(cur)
        seed_history(cur)
        cur.execute("SELECT 1 FROM Users WHERE Email = 'demo@albaha-restaurant.sa'")
        if cur.fetchone():
            return

        password = hash_password(DEMO_PASSWORD)
        cur.execute(
            """INSERT INTO Users (Name, Email, Phone, Password_Hash, User_Type)
               VALUES ('مطعم الباحة الشعبي', 'demo@albaha-restaurant.sa', '0500000010', %s, 'RESTAURANT')""",
            (password,),
        )
        restaurant_user = cur.lastrowid
        cur.execute(
            "INSERT INTO Restaurants (User_ID, Commercial_Register, Location_Lat, Location_Lng) VALUES (%s, '5800000001', %s, %s)",
            (restaurant_user, ALBAHA[0] + 0.004, ALBAHA[1] + 0.003),
        )

        cur.execute(
            """INSERT INTO Users (Name, Email, Phone, Password_Hash, User_Type)
               VALUES ('جمعية إطعام الباحة', 'charity@demo.sa', '0500000020', %s, 'CHARITY')""",
            (password,),
        )
        cur.execute(
            """INSERT INTO Charities (User_ID, License_Number, Authorized_Person, Location_Lat, Location_Lng, Coverage_Radius_KM)
               VALUES (%s, 'CH-1001', 'عبدالله الغامدي', %s, %s, 30)""",
            (cur.lastrowid, ALBAHA[0] - 0.01, ALBAHA[1] - 0.006),
        )

        cur.execute(
            "INSERT INTO Users (Name, Phone, Password_Hash, User_Type) VALUES ('سارة الزهراني', '0500000001', %s, 'INDIVIDUAL')",
            (password,),
        )
        individual_user = cur.lastrowid

        now = utc_now()
        meals = [
            (restaurant_user, "كبسة دجاج", "RICE_GRAINS", 6.5, 0.008, 0.002, 5),
            (restaurant_user, "خبز تميس", "BREAD_BAKERY", 3.0, 0.006, -0.004, 3),
            (restaurant_user, "سلطة خضار", "FRUITS_VEGETABLES", 2.0, -0.003, 0.009, 8),
            (individual_user, "معمول منزلي", "SWEETS", 1.5, 0.015, 0.012, 12),
        ]
        for owner, title, category, kg, dlat, dlng, hours in meals:
            cur.execute(
                """INSERT INTO Meals (Owner_User_ID, Title, AI_Category, AI_Confidence, Quantity_KG,
                                      Location_Lat, Location_Lng, Expiry_Time)
                   VALUES (%s, %s, %s, 0.9, %s, %s, %s, %s)""",
                (owner, title, category, kg, ALBAHA[0] + dlat, ALBAHA[1] + dlng, now + timedelta(hours=hours)),
            )


def seed_pending(cur):
    """A restaurant and a charity waiting for the admin, to demo FR-12 verification."""
    cur.execute("SELECT 1 FROM Users WHERE Email = 'pending@albaha-bakery.sa'")
    if cur.fetchone():
        return
    password = hash_password(DEMO_PASSWORD)

    cur.execute(
        """INSERT INTO Users (Name, Email, Phone, Password_Hash, User_Type, Verification_Status)
           VALUES ('مخبز الباحة الحديث', 'pending@albaha-bakery.sa', '0500000030', %s, 'RESTAURANT', 'PENDING')""",
        (password,),
    )
    cur.execute(
        "INSERT INTO Restaurants (User_ID, Commercial_Register, Location_Lat, Location_Lng) VALUES (%s, '5800000002', %s, %s)",
        (cur.lastrowid, ALBAHA[0] + 0.012, ALBAHA[1] - 0.004),
    )

    cur.execute(
        """INSERT INTO Users (Name, Phone, Password_Hash, User_Type, Verification_Status)
           VALUES ('جمعية البر بالمندق', '0500000040', %s, 'CHARITY', 'PENDING')""",
        (password,),
    )
    cur.execute(
        """INSERT INTO Charities (User_ID, License_Number, Authorized_Person, Location_Lat, Location_Lng, Coverage_Radius_KM)
           VALUES (%s, 'CH-2002', 'سعيد الزهراني', %s, %s, 20)""",
        (cur.lastrowid, ALBAHA[0] + 0.03, ALBAHA[1] - 0.02),
    )


def seed_history(cur):
    """Delivered donations from the last 5 months, so the dashboard chart has a real curve."""
    cur.execute("SELECT COUNT(*) AS n FROM Meals WHERE Created_At < DATE_FORMAT(UTC_TIMESTAMP(), '%Y-%m-01')")
    if cur.fetchone()["n"] > 0:
        return
    cur.execute("SELECT User_ID FROM Users WHERE Email = 'demo@albaha-restaurant.sa'")
    restaurant = cur.fetchone()
    cur.execute("SELECT User_ID FROM Charities WHERE License_Number = 'CH-1001'")
    charity = cur.fetchone()
    if restaurant is None or charity is None:
        return

    per_month = [4, 3, 8, 7, 11]  # oldest month first
    foods = [("كبسة لحم", "RICE_GRAINS", 6.0), ("خبز وصامولي", "BREAD_BAKERY", 3.5), ("مندي دجاج", "COOKED_MEALS", 8.0)]
    this_month = utc_now().replace(day=1, hour=12, minute=0, second=0, microsecond=0)
    for back, count in zip(range(5, 0, -1), per_month):
        month_start = (this_month - timedelta(days=back * 30)).replace(day=1)
        for i in range(count):
            title, category, kg = foods[i % len(foods)]
            created = month_start + timedelta(days=(i * 3) % 27)
            cur.execute(
                """INSERT INTO Meals (Owner_User_ID, Title, AI_Category, AI_Confidence, Quantity_KG,
                                      Location_Lat, Location_Lng, Expiry_Time, Status, Created_At)
                   VALUES (%s, %s, %s, 0.9, %s, %s, %s, %s, 'DELIVERED', %s)""",
                (restaurant["User_ID"], title, category, kg, ALBAHA[0], ALBAHA[1], created + timedelta(hours=6), created),
            )
            cur.execute(
                """INSERT INTO Orders (Meal_ID, Requester_User_ID, Order_Date, Logistics_Status, Delivered_At)
                   VALUES (%s, %s, %s, 'DELIVERED', %s)""",
                (cur.lastrowid, charity["User_ID"], created + timedelta(hours=1), created + timedelta(hours=2)),
            )
