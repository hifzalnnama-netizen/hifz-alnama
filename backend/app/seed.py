"""Creates the admin account and, with SEED_DEMO, the demo accounts and meals listed in README."""
from datetime import timedelta

from app import config
from app.db import get_cursor, utc_now
from app.security import hash_password

DEMO_PASSWORD = "Demo@12345"
ALBAHA = (20.0129, 41.4677)  # lat, lng of Al-Baha city center

DEMO_MEALS = [
    # title, category, kg, lat offset, lng offset, hours until expiry
    ("كبسة دجاج", "RICE_GRAINS", 6.5, 0.008, 0.002, 5),
    ("خبز تميس", "BREAD_BAKERY", 3.0, 0.006, -0.004, 3),
    ("سلطة خضار", "FRUITS_VEGETABLES", 2.0, -0.003, 0.009, 8),
    ("معمول منزلي", "SWEETS", 1.5, 0.015, 0.012, 12),
]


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
        seed_accounts(cur)
        seed_pending(cur)
        seed_history(cur)
        seed_meals(cur)


def seed_accounts(cur):
    cur.execute("SELECT 1 FROM Users WHERE Email = 'demo@albaha-restaurant.sa'")
    if cur.fetchone():
        return
    password = hash_password(DEMO_PASSWORD)
    cur.execute(
        """INSERT INTO Users (Name, Email, Phone, Password_Hash, User_Type, Email_Verified)
           VALUES ('مطعم الباحة الشعبي', 'demo@albaha-restaurant.sa', '0500000010', %s, 'RESTAURANT', TRUE)""",
        (password,),
    )
    cur.execute(
        "INSERT INTO Restaurants (User_ID, Commercial_Register, Location_Lat, Location_Lng) VALUES (%s, '5800000001', %s, %s)",
        (cur.lastrowid, ALBAHA[0] + 0.004, ALBAHA[1] + 0.003),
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


def seed_pending(cur):
    """A restaurant and a charity waiting for the admin, to demo FR-12 verification."""
    cur.execute("SELECT 1 FROM Users WHERE Email = 'pending@albaha-bakery.sa'")
    if cur.fetchone():
        return
    password = hash_password(DEMO_PASSWORD)

    cur.execute(
        """INSERT INTO Users (Name, Email, Phone, Password_Hash, User_Type, Verification_Status, Email_Verified)
           VALUES ('مخبز الباحة الحديث', 'pending@albaha-bakery.sa', '0500000030', %s, 'RESTAURANT', 'PENDING', TRUE)""",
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


def demo_users(cur):
    cur.execute("SELECT User_ID FROM Users WHERE Email = 'demo@albaha-restaurant.sa'")
    restaurant = cur.fetchone()["User_ID"]
    cur.execute("SELECT User_ID FROM Users WHERE Phone = '0500000001'")
    individual = cur.fetchone()["User_ID"]
    cur.execute("SELECT User_ID FROM Charities WHERE License_Number = 'CH-1001'")
    charity = cur.fetchone()["User_ID"]
    return restaurant, individual, charity


def seed_meals(cur):
    """Four meals around Al-Baha. Re-created whenever none is left, so a demo always has something to reserve."""
    restaurant, individual, _ = demo_users(cur)
    cur.execute(
        "SELECT 1 FROM Meals WHERE Owner_User_ID = %s AND Status = 'AVAILABLE' AND Expiry_Time > UTC_TIMESTAMP()",
        (restaurant,),
    )
    if cur.fetchone():
        return
    now = utc_now()
    for title, category, kg, dlat, dlng, hours in DEMO_MEALS:
        owner = individual if category == "SWEETS" else restaurant  # the home-made sweets are the individual's donation (FR-10)
        cur.execute(
            """INSERT INTO Meals (Owner_User_ID, Title, AI_Category, AI_Confidence, Quantity_KG,
                                  Location_Lat, Location_Lng, Expiry_Time)
               VALUES (%s, %s, %s, 0.9, %s, %s, %s, %s)""",
            (owner, title, category, kg, ALBAHA[0] + dlat, ALBAHA[1] + dlng, now + timedelta(hours=hours)),
        )


def seed_history(cur):
    """Delivered donations from the last 5 months, so the dashboard chart has a real curve."""
    cur.execute("SELECT COUNT(*) AS n FROM Meals WHERE Created_At < DATE_FORMAT(UTC_TIMESTAMP(), '%Y-%m-01')")
    if cur.fetchone()["n"] > 0:
        return
    restaurant, _, charity = demo_users(cur)

    per_month = [4, 3, 8, 7, 11]  # oldest month first
    foods = [("كبسة لحم", "RICE_GRAINS", 6.0), ("خبز وصامولي", "BREAD_BAKERY", 3.5), ("مندي دجاج", "COOKED_MEALS", 8.0)]
    month_start = utc_now().replace(day=1, hour=12, minute=0, second=0, microsecond=0)
    months = []
    for _ in per_month:
        # back one calendar month: the day before the 1st, then its 1st
        month_start = (month_start - timedelta(days=1)).replace(day=1)
        months.insert(0, month_start)
    for month_start, count in zip(months, per_month):
        for i in range(count):
            title, category, kg = foods[i % len(foods)]
            created = month_start + timedelta(days=(i * 3) % 27)  # every 3 days, wrapped so it never leaves the month (even February)
            cur.execute(
                """INSERT INTO Meals (Owner_User_ID, Title, AI_Category, AI_Confidence, Quantity_KG,
                                      Location_Lat, Location_Lng, Expiry_Time, Status, Created_At)
                   VALUES (%s, %s, %s, 0.9, %s, %s, %s, %s, 'DELIVERED', %s)""",
                (restaurant, title, category, kg, ALBAHA[0], ALBAHA[1], created + timedelta(hours=6), created),
            )
            cur.execute(
                """INSERT INTO Orders (Meal_ID, Requester_User_ID, Order_Date, Logistics_Status, Delivered_At)
                   VALUES (%s, %s, %s, 'DELIVERED', %s)""",
                (cur.lastrowid, charity, created + timedelta(hours=1), created + timedelta(hours=2)),
            )
