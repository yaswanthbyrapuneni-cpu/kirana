import re
from app.config import settings
from app.db.repositories.sessions import get_or_create_session, update_session
from app.db.repositories.conversations import log_message
from app.db.repositories.stores import get_nearby_stores
from app.services.whatsapp import send_text
from app.services.location import find_stores_for_customer, parse_location_from_message
from app.utils.logger import get_logger

logger = get_logger(__name__)

_ASK_LOCATION_MSG = (
    "Namaskaram! 🙏\n"
    "Daggaralo unna kirana shops chudadaniki mee location share cheyyandi.\n\n"
    "_(WhatsApp lo location pin share cheyyandi, "
    "ledante area + landmark type cheyyandi — ex: 'Akkayyapalem, near temple')_"
)

_NO_STORES_MSG = (
    "Sorry, mee area lo registered shops ippudu levu. 🙏\n"
    "Koddiga wait chesi try cheyyandi — maa platform grow avutundi!"
)


async def handle_discovery(
    from_number: str,
    message: dict,
    receiving_number_id: str,
    meta_message_id: str | None,
) -> None:
    session = get_or_create_session(from_number)
    message_type = message.get("type")

    log_message(
        direction="inbound",
        from_number=from_number,
        to_number=receiving_number_id,
        body=_extract_body(message),
        message_type=message_type,
        customer_phone=from_number,
        meta_message_id=meta_message_id,
    )

    # Greeting → if location known, re-show stores; otherwise ask for location
    if _is_greeting(message):
        has_location = bool(session.get("context", {}).get("lat"))
        update_session(session["id"], {
            "stores_shown": [],
            "search_radius_km": settings.initial_search_radius_km,
            "state": "discovering",
        })
        session["stores_shown"] = []
        session["search_radius_km"] = settings.initial_search_radius_km
        if has_location:
            await _send_nearby_stores(from_number, session, receiving_number_id)
        else:
            await send_text(receiving_number_id, from_number, _ASK_LOCATION_MSG)
            _log_outbound(from_number, receiving_number_id, _ASK_LOCATION_MSG)
        return

    # Customer asking for next store
    if session["state"] in ("discovering", "completed") and _is_next_store_request(message):
        await _send_next_stores(from_number, session, receiving_number_id)
        return

    # Location received — find nearby stores
    coords = parse_location_from_message(message)
    if coords and coords[0] is not None:
        lat, lng = coords
        update_session(session["id"], {"context": {**session["context"], "lat": lat, "lng": lng}})
        session["context"]["lat"] = lat
        session["context"]["lng"] = lng
        await _send_nearby_stores(from_number, session, receiving_number_id)
        return

    # Text that might be an area name — ask for location pin for now
    # Phase 2: resolve area text to coordinates via Maps API
    if message_type == "text":
        text = (message.get("text") or {}).get("body", "").strip()
        if session["state"] == "discovering" and session.get("context", {}).get("lat") is None:
            # Re-ask for location
            await send_text(receiving_number_id, from_number, _ASK_LOCATION_MSG)
            _log_outbound(from_number, receiving_number_id, _ASK_LOCATION_MSG)
            return

        # If they already have a location in session, treat text as next-store request
        if session.get("context", {}).get("lat"):
            await _send_next_stores(from_number, session, receiving_number_id)
            return

    # Default — ask for location
    await send_text(receiving_number_id, from_number, _ASK_LOCATION_MSG)
    _log_outbound(from_number, receiving_number_id, _ASK_LOCATION_MSG)


async def _send_nearby_stores(from_number: str, session: dict, number_id: str) -> None:
    lat = session["context"]["lat"]
    lng = session["context"]["lng"]
    stores_shown = session.get("stores_shown") or []
    radius = session.get("search_radius_km") or settings.initial_search_radius_km

    stores, radius_used = find_stores_for_customer(lat, lng, stores_shown, radius)

    if not stores:
        await send_text(number_id, from_number, _NO_STORES_MSG)
        _log_outbound(from_number, number_id, _NO_STORES_MSG)
        return

    newly_shown = [s["phone_numbers"][0]["number"] for s in stores if s.get("phone_numbers")]
    expanded = radius_used > (session.get("search_radius_km") or settings.initial_search_radius_km)

    reply = _format_store_list(stores, expanded)
    await send_text(number_id, from_number, reply)
    _log_outbound(from_number, number_id, reply)

    update_session(session["id"], {
        "stores_shown": list(set(stores_shown + newly_shown)),
        "search_radius_km": radius_used,
        "state": "discovering",
    })


async def _send_next_stores(from_number: str, session: dict, number_id: str) -> None:
    lat = session.get("context", {}).get("lat")
    lng = session.get("context", {}).get("lng")

    if not lat or not lng:
        await send_text(number_id, from_number, _ASK_LOCATION_MSG)
        _log_outbound(from_number, number_id, _ASK_LOCATION_MSG)
        return

    await _send_nearby_stores(from_number, session, number_id)


def _format_store_list(stores: list[dict], expanded: bool) -> str:
    lines = []
    if expanded:
        lines.append("Mee daggaralo shops levu — koddiga dooranga unnavi chupistunnamu 📍\n")
    else:
        lines.append("Mee daggaralo shops unnai 📍\n")

    for store in stores[:3]:  # Show max 3 at a time
        number = store["phone_numbers"][0]["number"] if store.get("phone_numbers") else "N/A"
        lines.append(
            f"🏪 *{store['store_name']}* — {store['distance_km']}km\n"
            f"WhatsApp: {number}"
        )

    lines.append("\nOka shop ki message cheyyandi — meeru reply istaaru! 👇")
    return "\n\n".join(lines) if expanded else "\n".join(lines)


def _is_greeting(message: dict) -> bool:
    if message.get("type") != "text":
        return False
    text = (message.get("text") or {}).get("body", "").strip().lower()
    return bool(re.fullmatch(r"(hi+|hello+|hey+|namaskaram|namaskar|నమస్కారం|hlo|helo|yo|start|restart|menu|help)", text))


def _is_next_store_request(message: dict) -> bool:
    if message.get("type") != "text":
        return False
    text = (message.get("text") or {}).get("body", "").lower().strip()
    keywords = ["next", "next shop", "inkoka shop", "chupinchu", "other shop", "vere shop", "anni items levu"]
    return any(k in text for k in keywords)


def _extract_body(message: dict) -> str:
    if message.get("type") == "text":
        return (message.get("text") or {}).get("body", "")
    if message.get("type") == "location":
        loc = message.get("location", {})
        return f"[location: {loc.get('latitude')},{loc.get('longitude')}]"
    return f"[{message.get('type')}]"


def _log_outbound(to: str, from_number_id: str, body: str) -> None:
    log_message(
        direction="outbound",
        from_number=from_number_id,
        to_number=to,
        body=body,
        customer_phone=to,
    )
