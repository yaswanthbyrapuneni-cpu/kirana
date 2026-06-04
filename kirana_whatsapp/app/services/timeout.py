from datetime import datetime, timedelta, timezone
from app.db.client import get_client
from app.db.repositories.stores import get_nearby_stores
from app.services.whatsapp import send_text
from app.db.repositories.conversations import log_message
from app.config import settings
from app.utils.logger import get_logger

logger = get_logger(__name__)


async def check_timed_out_sessions() -> None:
    """
    Runs on a schedule. Finds sessions in 'awaiting_reply' state
    where the owner hasn't replied within the timeout window.
    Notifies the customer and suggests the next nearby store.
    """
    client = get_client()
    cutoff = (
        datetime.now(timezone.utc) - timedelta(minutes=settings.owner_reply_timeout_minutes)
    ).isoformat()

    result = (
        client.table("sessions")
        .select("*, stores(store_name, latitude, longitude, phone_numbers(number, meta_number_id))")
        .eq("state", "awaiting_reply")
        .lt("updated_at", cutoff)
        .execute()
    )

    sessions = result.data or []
    logger.info(f"Timeout check: {len(sessions)} sessions timed out")

    for session in sessions:
        await _handle_timeout(session, client)


async def _handle_timeout(session: dict, client) -> None:
    customer_phone = session["customer_phone"]
    store = session.get("stores")
    stores_shown = session.get("stores_shown") or []
    lat = session.get("context", {}).get("lat")
    lng = session.get("context", {}).get("lng")

    # Find the central number to send from
    central = _get_central_number(client)
    if not central:
        logger.error("Central number not found — cannot send timeout message")
        return

    if lat and lng:
        next_stores = get_nearby_stores(lat, lng, session.get("search_radius_km", 2.0), stores_shown)
    else:
        next_stores = []

    store_name = store["store_name"] if store else "Shop"

    if next_stores:
        next_store = next_stores[0]
        next_number = next_store["phone_numbers"][0]["number"] if next_store.get("phone_numbers") else None
        msg = (
            f"*{store_name}* ippudu busy gaa unnaru — reply raaledu. ⏰\n\n"
            f"Next shop try chestava?\n\n"
            f"🏪 *{next_store['store_name']}* — {next_store['distance_km']}km\n"
            f"WhatsApp: {next_number}"
        )
        # Add next store to shown list and update session
        new_stores_shown = stores_shown + ([next_number] if next_number else [])
        client.table("sessions").update({
            "state": "discovering",
            "stores_shown": new_stores_shown,
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }).eq("id", session["id"]).execute()
    else:
        msg = (
            f"*{store_name}* reply ivvaledu. ⏰\n\n"
            f"Sorry, mee area lo try cheyyadaniki inkoka shop ledu. 🙏\n"
            f"Koddiga wait chesi try cheyyandi."
        )
        client.table("sessions").update({
            "state": "completed",
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }).eq("id", session["id"]).execute()

    await send_text(central["meta_number_id"], customer_phone, msg)
    log_message(
        direction="outbound",
        from_number=central["meta_number_id"],
        to_number=customer_phone,
        body=msg,
        customer_phone=customer_phone,
    )


def _get_central_number(client) -> dict | None:
    result = (
        client.table("phone_numbers")
        .select("number, meta_number_id")
        .eq("role", "central")
        .limit(1)
        .execute()
    )
    return result.data[0] if result.data else None
