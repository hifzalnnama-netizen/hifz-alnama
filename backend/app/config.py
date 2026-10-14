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

# In dev mode OTP and reset codes are also returned in the API response, because SMS is not connected.
DEV_MODE = env_bool("DEV_MODE", True)

ADMIN_EMAIL = os.getenv("ADMIN_EMAIL", "admin@hifz.sa")
ADMIN_PASSWORD = os.getenv("ADMIN_PASSWORD", "Admin@12345")
SEED_DEMO = env_bool("SEED_DEMO", True)

# mock = no Google account needed, vertex = Vertex AI, gemini = Gemini API key
AI_MODE = os.getenv("AI_MODE", "mock")
GOOGLE_CLOUD_PROJECT = os.getenv("GOOGLE_CLOUD_PROJECT", "")
GOOGLE_CLOUD_LOCATION = os.getenv("GOOGLE_CLOUD_LOCATION", "us-central1")
GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "")
GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-flash-latest")
# used when the main model is busy (Google answers 503 / 429 at peak times)
GEMINI_FALLBACK_MODEL = os.getenv("GEMINI_FALLBACK_MODEL", "gemini-flash-lite-latest")
AI_LOW_CONFIDENCE = float(os.getenv("AI_LOW_CONFIDENCE", "0.6"))

# Empty key = routes are calculated locally (straight lines, nearest stop first).
GOOGLE_MAPS_API_KEY = os.getenv("GOOGLE_MAPS_API_KEY", "")

# Comma separated OAuth client IDs, used to check Google / Apple sign-in tokens.
GOOGLE_CLIENT_IDS = [c.strip() for c in os.getenv("GOOGLE_CLIENT_IDS", "").split(",") if c.strip()]
APPLE_CLIENT_IDS = [c.strip() for c in os.getenv("APPLE_CLIENT_IDS", "").split(",") if c.strip()]

# Email for reset / sign-in codes, through any SMTP service (see README section 3).
SMTP_HOST = os.getenv("SMTP_HOST", "")
SMTP_PORT = int(os.getenv("SMTP_PORT") or "587")
SMTP_USER = os.getenv("SMTP_USER", "")
SMTP_PASS = os.getenv("SMTP_PASS", "").replace(" ", "")  # Google shows app passwords with spaces
# the address people see the email coming from; Gmail uses the login itself
SMTP_FROM = os.getenv("SMTP_FROM", "") or SMTP_USER

# the admin's calendar days in reports are in this time zone (Saudi Arabia)
LOCAL_TZ = os.getenv("LOCAL_TZ", "+03:00")

UPLOAD_DIR = os.getenv("UPLOAD_DIR", os.path.join(os.path.dirname(os.path.dirname(__file__)), "uploads"))
