from app.db.client import get_client
from app.db.repositories.sessions import get_active_session, update_session
from app.db.repositories.conversations import log_message
from app.services.whatsapp import send_text
from app.services.nlp import parse_order, format_order_for_owner
from app.utils.logger import get_logger
from datetime import datetime, timezone

logger = get_logger(__name__)


async def handle_relay(
    from_number: str,
    message: dict,
    receiving_number_id: str,
    meta_message_id: str | None,
) -> None:
    store = _get_store_by_number_id(receiving_number_id)
    if not store:
        logger.warning(f"No store found for number_id: {receiving_number_id}")
        return

    body = _extract_body(message)
    message_type = message.get("type", "text")

    log_message(
        direction="inbound",
        from_number=from_number,
        to_number=receiving_number_id,
        body=body,
        message_type=message_type,
        store_id=store["id"],
        customer_phone=from_number,
        meta_message_id=meta_message_id,
    )

    # Check if this is the owner replying to a forwarded order
    if from_number == store["owner_whatsapp"]:
        await _relay_owner_reply_to_customer(from_number, body, store, receiving_number_id)
        return

    # Customer sending an order to this store
    await _forward_order_to_owner(from_number, body, store, receiving_number_id)


async def _forward_order_to_owner(
    customer_phone: str,
    raw_message: str,
    store: dict,
    store_number_id: str,
) -> None:
    # Parse the order items via GPT-4o
    items = await parse_order(raw_message)
    formatted = format_order_for_owner(items, customer_phone, raw_message)

    owner_number = store["owner_whatsapp"]
    success = await send_text(store_number_id, owner_number, formatted)

    if success:
        log_message(
            direction="outbound",
            from_number=store_number_id,
            to_number=owner_number,
            body=formatted,
            store_id=store["id"],
        )
        # Update session state
        session = get_active_session(customer_phone)
        if session:
            update_session(session["id"], {
                "state": "awaiting_reply",
                "current_store_id": store["id"],
                "context": {
                    **session.get("context", {}),
                    "last_order_raw": raw_message,
                    "last_order_items": items,
                    "forwarded_at": datetime.now(timezone.utc).isoformat(),
                },
            })
        # Acknowledge to customer
        ack = (
            f"Mee order *{store['store_name']}* ki reach ayindi! ✅\n"
            f"Meeru check chesi reply istaaru — ikkade update vastundi. 🙏"
        )
        await send_text(store_number_id, customer_phone, ack)
        log_message(
            direction="outbound",
            from_number=store_number_id,
            to_number=customer_phone,
            body=ack,
            store_id=store["id"],
            customer_phone=customer_phone,
        )
    else:
        logger.error(f"Failed to forward order from {customer_phone} to owner {owner_number}")


async def _relay_owner_reply_to_customer(
    owner_number: str,
    reply_body: str,
    store: dict,
    store_number_id: str,
) -> None:
    # Find the customer this reply is for via active session
    customer_phone = _get_awaiting_customer(store["id"])
    if not customer_phone:
        logger.warning(f"Owner {owner_number} replied but no awaiting customer found for store {store['id']}")
        return

    formatted_reply = (
        f"*{store['store_name']}* reply:\n\n"
        f"{reply_body}"
    )
    success = await send_text(store_number_id, customer_phone, formatted_reply)

    if success:
        log_message(
            direction="outbound",
            from_number=store_number_id,
            to_number=customer_phone,
            body=formatted_reply,
            store_id=store["id"],
            customer_phone=customer_phone,
        )
        # Update session — owner has replied, ball is in customer's court
        session = get_active_session(customer_phone)
        if session:
            update_session(session["id"], {"state": "ordering"})


def _get_store_by_number_id(phone_number_id: str) -> dict | None:
    client = get_client()
    result = (
        client.table("phone_numbers")
        .select("store_id, stores(*)")
        .eq("meta_number_id", phone_number_id)
        .eq("role", "store")
        .maybe_single()
        .execute()
    )
    if result.data and result.data.get("stores"):
        return result.data["stores"]
    return None


def _get_awaiting_customer(store_id: str) -> str | None:
    client = get_client()
    result = (
        client.table("sessions")
        .select("customer_phone")
        .eq("current_store_id", store_id)
        .eq("state", "awaiting_reply")
        .order("updated_at", desc=True)
        .limit(1)
        .execute()
    )
    if result.data:
        return result.data[0]["customer_phone"]
    return None


def _extract_body(message: dict) -> str:
    if message.get("type") == "text":
        return (message.get("text") or {}).get("body", "")
    if message.get("type") == "location":
        loc = message.get("location", {})
        return f"[location: {loc.get('latitude')},{loc.get('longitude')}]"
    return f"[{message.get('type')}]"
