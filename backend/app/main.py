"""API gateway: one FastAPI app, one router per service (REQUIREMENTS.md section 7)."""
import logging
import os
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from app import config, db
from app.routers import admin, auth, meals, notifications, orders
from app.seed import seed
from app.services import email

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")


@asynccontextmanager
async def lifespan(app):
    db.wait_for_db()
    conn = db.connect()
    db.apply_schema(conn)
    conn.close()
    seed()
    yield


app = FastAPI(title="Hifz Al-Na'ma API", version="1.0.0", lifespan=lifespan)

# the Flutter web build runs on another port, so the browser needs CORS
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

app.include_router(auth.router, prefix="/api/v1")
app.include_router(meals.router, prefix="/api/v1")
app.include_router(orders.router, prefix="/api/v1")
app.include_router(notifications.router, prefix="/api/v1")
app.include_router(admin.router, prefix="/api/v1")

os.makedirs(config.UPLOAD_DIR, exist_ok=True)
app.mount("/uploads", StaticFiles(directory=config.UPLOAD_DIR), name="uploads")


@app.get("/health")
def health():
    return {
        "status": "ok",
        "ai_mode": config.AI_MODE,
        "maps": "google" if config.GOOGLE_MAPS_API_KEY else "local",
        "email": email.enabled(),
    }
