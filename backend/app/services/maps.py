"""Smart matching & geo-routing service (FR-6, FR-8).

With GOOGLE_MAPS_API_KEY set, routes come from the Google Routes API with waypoint
optimization. Without a key (or if Google fails) we order the stops nearest-first
and draw straight lines, so the app still works offline.
"""
import logging
import math

import httpx

from app import config

log = logging.getLogger("maps")

ROUTES_URL = "https://routes.googleapis.com/directions/v2:computeRoutes"


def distance_km(lat1, lng1, lat2, lng2):
    # haversine formula
    r = 6371.0  # Earth radius in km
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def optimize_route(origin, stops):
    """origin = (lat, lng). stops = list of dicts with lat, lng and any extra fields.
    The courier starts at origin, visits every stop and comes back."""
    if config.GOOGLE_MAPS_API_KEY and stops:
        try:
            return _google_route(origin, stops)
        except Exception as e:
            log.warning("Google Routes failed, using local route: %s", e)
    return _local_route(origin, stops)


def _local_route(origin, stops):
    remaining = list(stops)
    ordered = []
    here = origin
    total = 0.0
    while remaining:
        # the stop closest to where we are now
        nearest = min(remaining, key=lambda s: distance_km(here[0], here[1], s["lat"], s["lng"]))
        total += distance_km(here[0], here[1], nearest["lat"], nearest["lng"])
        ordered.append(nearest)
        remaining.remove(nearest)
        here = (nearest["lat"], nearest["lng"])
    total += distance_km(here[0], here[1], origin[0], origin[1])

    # the line to draw: start, every stop in order, back to start
    points = [list(origin)] + [[s["lat"], s["lng"]] for s in ordered] + [list(origin)]
    return {
        "provider": "local",
        "stops": ordered,
        "distance_km": round(total, 2),
        # rough city driving speed of 30 km/h
        "duration_min": round(total / 30 * 60),
        "polyline": points,
    }


def _google_route(origin, stops):
    def point(lat, lng):
        return {"location": {"latLng": {"latitude": lat, "longitude": lng}}}

    body = {
        "origin": point(*origin),
        "destination": point(*origin),
        "intermediates": [point(s["lat"], s["lng"]) for s in stops],
        "travelMode": "DRIVE",
        "optimizeWaypointOrder": True,
    }
    headers = {
        "X-Goog-Api-Key": config.GOOGLE_MAPS_API_KEY,
        "X-Goog-FieldMask": "routes.distanceMeters,routes.duration,routes.polyline.encodedPolyline,"
        "routes.optimizedIntermediateWaypointIndex",
    }
    res = httpx.post(ROUTES_URL, json=body, headers=headers, timeout=10)
    res.raise_for_status()
    route = res.json()["routes"][0]

    # if Google sends no order back, keep the stops as given (0, 1, 2 ...)
    order = route.get("optimizedIntermediateWaypointIndex") or list(range(len(stops)))
    seconds = int(route.get("duration", "0s").rstrip("s"))  # Google sends the duration as "1234s"
    return {
        "provider": "google",
        "stops": [stops[i] for i in order],
        "distance_km": round(route.get("distanceMeters", 0) / 1000, 2),
        "duration_min": round(seconds / 60),
        "polyline": decode_polyline(route["polyline"]["encodedPolyline"]),
    }


def decode_polyline(encoded):
    """Google encoded polyline -> [[lat, lng], ...]

    Google's own format (developers.google.com/maps/documentation/utilities/polylinealgorithm):
    every point is two numbers, the change in lat and in lng since the previous point, times 1e5.
    Each number is cut into 5-bit chunks, lowest chunk first; chunk + 63 makes it a printable
    character, and the 0x20 bit on a chunk means "more chunks follow". The lowest bit is the sign.
    """
    points = []
    index = 0
    lat = 0
    lng = 0
    while index < len(encoded):
        for is_lng in (False, True):
            shift = 0
            result = 0
            while True:
                b = ord(encoded[index]) - 63  # characters start at '?' (63)
                index += 1
                result |= (b & 0x1F) << shift  # add the 5 bits of this chunk
                shift += 5
                if b < 0x20:  # no "more chunks" bit, this number is complete
                    break
            # the lowest bit is the sign, the rest is the value
            if result & 1:
                delta = ~(result >> 1)
            else:
                delta = result >> 1
            if is_lng:
                lng += delta
            else:
                lat += delta
        points.append([lat / 1e5, lng / 1e5])
    return points
