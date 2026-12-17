"""Deterministic geospatial, duplicate-detection, OSM Overpass, and priority formula tools."""

from __future__ import annotations

import math
from datetime import datetime, timezone
from typing import Any

import httpx

BASE32 = "0123456789bcdefghjkmnpqrstuvwxyz"
ROAD_IMPORTANCE = {"main road": 1.0, "collector": 0.6, "street": 0.3}
_OVERPASS_CACHE: dict[str, tuple[int, bool]] = {}


def encode_geohash(lat: float, lon: float, precision: int = 7) -> str:
    """Pure-Python geohash encoder (matches Flutter pure-Dart encoder bit-for-bit)."""
    lat_lo, lat_hi = -90.0, 90.0
    lon_lo, lon_hi = -180.0, 180.0
    bits = 0
    ch = 0
    even = True
    out: list[str] = []
    while len(out) < precision:
        if even:
            mid = (lon_lo + lon_hi) / 2.0
            if lon >= mid:
                ch = (ch << 1) | 1
                lon_lo = mid
            else:
                ch <<= 1
                lon_hi = mid
        else:
            mid = (lat_lo + lat_hi) / 2.0
            if lat >= mid:
                ch = (ch << 1) | 1
                lat_lo = mid
            else:
                ch <<= 1
                lat_hi = mid
        even = not even
        bits += 1
        if bits == 5:
            out.append(BASE32[ch])
            bits = 0
            ch = 0
    return "".join(out)


def geohash_neighbors(lat: float, lon: float, precision: int = 7) -> list[str]:
    """Return center geohash plus 8 surrounding cell prefixes (~153 m cell at precision 7)."""
    dlat = 0.0014
    dlon = 0.0016
    cells = set()
    for dy in (-dlat, 0.0, dlat):
        for dx in (-dlon, 0.0, dlon):
            cells.add(encode_geohash(lat + dy, lon + dx, precision=precision))
    return sorted(cells)


def haversine_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Great-circle distance in metres between two WGS84 points."""
    r = 6_371_000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2.0) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2.0) ** 2
    return 2.0 * r * math.asin(min(1.0, math.sqrt(a)))


def extract_lat_lon(report: dict[str, Any]) -> tuple[float, float]:
    loc = report.get("location")
    if isinstance(loc, dict):
        return float(loc.get("latitude", loc.get("lat", 0.0))), float(loc.get("longitude", loc.get("lng", loc.get("lon", 0.0))))
    if hasattr(loc, "latitude") and hasattr(loc, "longitude"):
        return float(loc.latitude), float(loc.longitude)
    return 0.0, 0.0


def primary_damage_class(report: dict[str, Any]) -> str | None:
    dets = report.get("detections") or []
    if not dets:
        return None
    best = max(dets, key=lambda d: float(d.get("confidence", 0.0)))
    return str(best.get("class"))


def filter_nearby_and_duplicates(
    target: dict[str, Any],
    candidates: list[dict[str, Any]],
    nearby_radius_m: float = 100.0,
    dup_radius_m: float = 25.0,
    dup_days: int = 7,
) -> tuple[list[dict[str, Any]], bool, str | None]:
    """Filter candidates within 100 m and flag likely duplicates (<=25 m, same class, <=7 days)."""
    t_id = target.get("id")
    t_lat, t_lon = extract_lat_lon(target)
    t_cls = primary_damage_class(target)
    t_time = _parse_ts(target.get("createdAt"))

    nearby: list[dict[str, Any]] = []
    is_dup = False
    dup_of: str | None = None

    for c in candidates:
        if c.get("id") == t_id:
            continue
        c_lat, c_lon = extract_lat_lon(c)
        dist = haversine_m(t_lat, t_lon, c_lat, c_lon)
        if dist <= nearby_radius_m:
            nearby.append({**c, "distance_m": round(dist, 1)})
            c_cls = primary_damage_class(c)
            c_time = _parse_ts(c.get("createdAt"))
            age_days = abs((t_time - c_time).total_seconds()) / 86400.0
            if not is_dup and dist <= dup_radius_m and t_cls and c_cls == t_cls and age_days <= dup_days:
                is_dup = True
                dup_of = str(c.get("id"))
    return nearby, is_dup, dup_of


def _parse_ts(val: Any) -> datetime:
    if isinstance(val, datetime):
        return val if val.tzinfo else val.replace(tzinfo=timezone.utc)
    if isinstance(val, str):
        try:
            dt = datetime.fromisoformat(val.replace("Z", "+00:00"))
            return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
        except ValueError:
            pass
    return datetime.now(timezone.utc)


def query_overpass_sensitive_poi(
    lat: float,
    lon: float,
    overpass_url: str = "https://overpass-api.de/api/interpreter",
    timeout_s: float = 5.0,
    radius_m: int = 250,
) -> tuple[int, bool]:
    """Query free OpenStreetMap Overpass API for nearby school/hospital/clinic (L in {0, 1})."""
    cache_key = encode_geohash(lat, lon, precision=6)
    if cache_key in _OVERPASS_CACHE:
        return _OVERPASS_CACHE[cache_key]

    query = (
        f"[out:json][timeout:{int(timeout_s)}];"
        f'(node["amenity"~"school|hospital|clinic"](around:{radius_m},{lat},{lon});'
        f'way["amenity"~"school|hospital|clinic"](around:{radius_m},{lat},{lon}););'
        "out count;"
    )
    try:
        resp = httpx.post(overpass_url, data={"data": query}, timeout=timeout_s)
        resp.raise_for_status()
        elements = resp.json().get("elements", [])
        total = int(elements[0].get("tags", {}).get("total", 0)) if elements else 0
        result = (1 if total > 0 else 0, False)
        _OVERPASS_CACHE[cache_key] = result
        return result
    except Exception:
        return 0, True


def compute_priority_formula(
    severity_score: float,
    road_type: str,
    nearby_count: int,
    days_unresolved: float,
    sensitive_poi_l: int,
) -> dict[str, float]:
    """Fixed formula P = 100 * (0.40*S + 0.20*R + 0.20*N + 0.10*A + 0.10*L)."""
    s = max(0.0, min(1.0, float(severity_score)))
    r = ROAD_IMPORTANCE.get(road_type.strip().lower(), 0.3)
    n = min(max(0, int(nearby_count)), 5) / 5.0
    a = min(max(0.0, float(days_unresolved)), 30.0) / 30.0
    l_val = 1.0 if int(sensitive_poi_l) >= 1 else 0.0
    score = 100.0 * (0.40 * s + 0.20 * r + 0.20 * n + 0.10 * a + 0.10 * l_val)
    return {
        "P": round(score, 2),
        "S": round(s, 4),
        "R": round(r, 4),
        "N": round(n, 4),
        "A": round(a, 4),
        "L": round(l_val, 4),
    }
