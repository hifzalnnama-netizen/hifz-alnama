"""AI ingestion service (FR-2): photo of food -> category + estimated quantity in kg.

AI_MODE=mock    works offline, gives a stable fake answer per photo (for demos and tests)
AI_MODE=vertex  Google Vertex AI (needs GOOGLE_CLOUD_PROJECT and a service account)
AI_MODE=gemini  Gemini API with GEMINI_API_KEY
"""
import hashlib
import json
import logging

from app import config

log = logging.getLogger("ai")

# code -> Arabic label shown in the app
CATEGORIES = {
    "COOKED_MEALS": "وجبات مطبوخة",
    "RICE_GRAINS": "أرز وحبوب",
    "BREAD_BAKERY": "خبز ومخبوزات",
    "SANDWICHES": "سندويتشات",
    "MEAT_POULTRY": "لحوم ودواجن",
    "FRUITS_VEGETABLES": "فواكه وخضروات",
    "DAIRY": "ألبان",
    "SWEETS": "حلويات",
    "BEVERAGES": "مشروبات",
    "OTHER": "أخرى",
}

PROMPT = (
    "You are helping a food rescue app. Look at this photo of surplus food. "
    "Reply with JSON only: "
    '{"category": one of [' + ", ".join(CATEGORIES) + "], "
    '"quantity_kg": estimated total weight in kilograms, '
    '"title_ar": a short Arabic name for the food, '
    '"confidence": number from 0 to 1}. '
    "If the photo does not show food, use category OTHER and confidence 0."
)

# Same photo twice = no second paid API call (cost control, §3.4)
_cache = {}


def mime_type(image):
    # every image format starts with its own fixed bytes ("magic bytes")
    if image[:3] == b"\xff\xd8\xff":
        return "image/jpeg"
    if image[:8] == b"\x89PNG\r\n\x1a\n":
        return "image/png"
    if image[:4] == b"RIFF" and image[8:12] == b"WEBP":
        return "image/webp"
    return None


def classify(image):
    key = hashlib.sha256(image).hexdigest()
    if key in _cache:
        return _cache[key]

    if config.AI_MODE == "mock":
        result = _mock(key)
    else:
        try:
            result = _google(image)
        except Exception as e:
            # Low confidence makes the app ask for manual entry (Table 4.4 alternative flow)
            log.warning("AI service failed: %s", e)
            return {"category": "OTHER", "quantity_kg": 0, "title_ar": "", "confidence": 0.0}

    _cache[key] = result
    return result


def _mock(key):
    # the photo's hash as a number, so the same photo always gets the same fake answer
    n = int(key[:8], 16)
    codes = list(CATEGORIES)[:-1]  # every category except OTHER
    return {
        "category": codes[n % len(codes)],
        "quantity_kg": round(1 + (n % 90) / 10, 1),  # 1.0 .. 9.9 kg
        "title_ar": "",
        "confidence": round(0.5 + (n % 46) / 100, 2),  # 0.50 .. 0.95, so some photos fall under AI_LOW_CONFIDENCE
    }


def _google(image):
    # imported here, not at the top, so mock mode never needs the google package loaded
    from google import genai
    from google.genai import types

    if config.AI_MODE == "vertex":
        client = genai.Client(vertexai=True, project=config.GOOGLE_CLOUD_PROJECT, location=config.GOOGLE_CLOUD_LOCATION)
    else:
        client = genai.Client(api_key=config.GEMINI_API_KEY)

    contents = [types.Part.from_bytes(data=image, mime_type=mime_type(image) or "image/jpeg"), PROMPT]
    settings = types.GenerateContentConfig(response_mime_type="application/json", temperature=0)
    try:
        response = client.models.generate_content(model=config.GEMINI_MODEL, contents=contents, config=settings)
    except genai.errors.APIError as e:
        if e.code not in (429, 503) or not config.GEMINI_FALLBACK_MODEL:
            raise
        log.info("%s is busy, trying %s", config.GEMINI_MODEL, config.GEMINI_FALLBACK_MODEL)
        response = client.models.generate_content(model=config.GEMINI_FALLBACK_MODEL, contents=contents, config=settings)
    data = json.loads(response.text)

    # never trust the model output blindly
    category = str(data.get("category", "OTHER")).upper()
    if category not in CATEGORIES:
        category = "OTHER"
    quantity = float(data.get("quantity_kg") or 0)
    quantity = min(max(quantity, 0), 500)  # keep it between 0 and 500 kg
    confidence = float(data.get("confidence") or 0)
    confidence = min(max(confidence, 0), 1)  # keep it between 0 and 1
    return {
        "category": category,
        "quantity_kg": round(quantity, 1),
        "title_ar": str(data.get("title_ar") or "")[:150],
        "confidence": round(confidence, 2),
    }
