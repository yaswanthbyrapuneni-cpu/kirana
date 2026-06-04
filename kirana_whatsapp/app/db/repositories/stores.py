from app.db.client import get_client
from app.utils.logger import get_logger
import math

logger = get_logger(__name__)


def get_store_by_whatsapp_number(number: str) -> dict | None:
    client = get_client()
    result = (
        client.table("phone_numbers")
        .select("*, stores(*)")
        .eq("number", number)
        .eq("role", "store")
        .maybe_single()
        .execute()
    )
    return result.data


def get_nearby_stores(lat: float, lng: float, radius_km: float, exclude_numbers: list[str]) -> list[dict]:
    client = get_client()
    result = (
        client.table("stores")
        .select("*, phone_numbers(number)")
        .eq("status", "active")
        .execute()
    )
    stores = result.data or []

    nearby = []
    for store in stores:
        store_numbers = [pn["number"] for pn in (store.get("phone_numbers") or [])]
        if any(n in exclude_numbers for n in store_numbers):
            continue
        distance = _haversine(lat, lng, store["latitude"], store["longitude"])
        if distance <= radius_km:
            store["distance_km"] = round(distance, 1)
            nearby.append(store)

    nearby.sort(key=lambda s: s["distance_km"])
    return nearby


def _haversine(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    R = 6371
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2) ** 2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
