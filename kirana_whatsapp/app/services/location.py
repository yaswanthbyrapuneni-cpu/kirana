from app.db.repositories.stores import get_nearby_stores
from app.config import settings
from app.utils.logger import get_logger

logger = get_logger(__name__)


def find_stores_for_customer(
    lat: float,
    lng: float,
    stores_already_shown: list[str],
    current_radius_km: float,
) -> tuple[list[dict], float]:
    """
    Returns (stores, radius_used).
    If no stores found within current radius, expands radius and tries again.
    Returns empty list only when max radius is exhausted.
    """
    radius = current_radius_km

    while radius <= settings.max_search_radius_km:
        stores = get_nearby_stores(lat, lng, radius, stores_already_shown)
        if stores:
            return stores, radius
        radius += settings.search_radius_increment_km
        logger.info(f"No stores at {radius - settings.search_radius_increment_km}km, expanding to {radius}km")

    return [], settings.max_search_radius_km


def parse_location_from_message(message: dict) -> tuple[float, float] | None:
    """Extracts lat/lng from a WhatsApp location message."""
    if message.get("type") == "location":
        loc = message.get("location", {})
        return loc.get("latitude"), loc.get("longitude")
    return None
