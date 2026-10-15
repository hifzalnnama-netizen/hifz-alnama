"""All settings come from environment variables (see .env.example)."""
import os

def env_bool(name, default):
    return os.getenv(name, str(default)).strip().lower() in ("1", "true", "yes", "on")
DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "3306"))
DB_USER = os.getenv("DB_USER", "hifz")
DB_PASSWORD = os.getenv("DB_PASSWORD", "hifz_pass")
DB_NAME = os.getenv("DB_NAME", "hifz")

JWT_SECRET = os.getenv("JWT_SECRET", "change-this-secret-before-deploying")
JWT_EXPIRE_MINUTES = int(os.getenv("JWT_EXPIRE_MINUTES", "1440"))

DEV_MODE = env_bool("DEV_MODE", True)

ADMIN_EMAIL = os.getenv("ADMIN_EMAIL", "admin@hifz.sa")
ADMIN_PASSWORD = os.getenv("ADMIN_PASSWORD", "Admin@12345")
SEED_DEMO = env_bool("SEED_DEMO", True)

AI_MODE = os.getenv("AI_MODE", "mock")  # mock works without a key; .env sets gemini
GOOGLE_CLOUD_PROJECT = os.getenv("GOOGLE_CLOUD_PROJECT", "")
GOOGLE_CLOUD_LOCATION = os.getenv("GOOGLE_CLOUD_LOCATION", "us-central1")
GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "")
GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-flash-latest")

GEMINI_FALLBACK_MODEL = os.getenv("GEMINI_FALLBACK_MODEL", "gemini-flash-lite-latest")
AI_LOW_CONFIDENCE = float(os.getenv("AI_LOW_CONFIDENCE", "0.6"))

GOOGLE_MAPS_API_KEY = os.getenv("GOOGLE_MAPS_API_KEY", "")

GOOGLE_CLIENT_IDS = [c.strip() for c in os.getenv("GOOGLE_CLIENT_IDS", "").split(",") if c.strip()]
APPLE_CLIENT_IDS = [c.strip() for c in os.getenv("APPLE_CLIENT_IDS", "").split(",") if c.strip()]

SMTP_HOST = os.getenv("SMTP_HOST", "")
SMTP_PORT = int(os.getenv("SMTP_PORT") or "587")  # "or", not a default: an empty SMTP_PORT= in .env would crash int("")
SMTP_USER = os.getenv("SMTP_USER", "")
SMTP_PASS = os.getenv("SMTP_PASS", "").replace(" ", "")  
SMTP_FROM = os.getenv("SMTP_FROM", "") or SMTP_USER

LOCAL_TZ = os.getenv("LOCAL_TZ", "+03:00")

BACKEND_DIR = os.path.dirname(os.path.dirname(__file__))  # the backend/ folder
UPLOAD_DIR = os.getenv("UPLOAD_DIR", os.path.join(BACKEND_DIR, "uploads"))
