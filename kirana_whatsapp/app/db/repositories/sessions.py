from datetime import datetime, timedelta, timezone
from app.db.client import get_client
from app.config import settings
from app.utils.logger import get_logger

logger = get_logger(__name__)

SESSION_TTL_HOURS = 24


def get_active_session(customer_phone: str) -> dict | None:
    client = get_client()
    now = datetime.now(timezone.utc).isoformat()
    result = (
        client.table("sessions")
        .select("*")
        .eq("customer_phone", customer_phone)
        .gt("expires_at", now)
        .order("created_at", desc=True)
        .limit(1)
        .execute()
    )
    data = result.data
    return data[0] if data else None


def create_session(customer_phone: str) -> dict:
    client = get_client()
    expires_at = (datetime.now(timezone.utc) + timedelta(hours=SESSION_TTL_HOURS)).isoformat()
    result = (
        client.table("sessions")
        .insert({
            "customer_phone": customer_phone,
            "stores_shown": [],
            "current_store_id": None,
            "state": "discovering",
            "context": {},
            "search_radius_km": settings.initial_search_radius_km,
            "expires_at": expires_at,
        })
        .execute()
    )
    return result.data[0]


def update_session(session_id: str, updates: dict) -> dict:
    client = get_client()
    updates["updated_at"] = datetime.now(timezone.utc).isoformat()
    result = (
        client.table("sessions")
        .update(updates)
        .eq("id", session_id)
        .execute()
    )
    return result.data[0]


def get_or_create_session(customer_phone: str) -> dict:
    session = get_active_session(customer_phone)
    if not session:
        session = create_session(customer_phone)
    return session
