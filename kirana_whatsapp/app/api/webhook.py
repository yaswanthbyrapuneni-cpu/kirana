from fastapi import APIRouter, Request, Response, HTTPException
from app.config import settings
from app.db.client import get_client
from app.db.repositories.conversations import is_duplicate
from app.handlers.discovery import handle_discovery
from app.handlers.relay import handle_relay
from app.utils.logger import get_logger

router = APIRouter()
logger = get_logger(__name__)


# ── Meta webhook verification ──────────────────────────────────────────────
@router.get("/webhook")
async def verify_webhook(request: Request):
    params = request.query_params
    if (
        params.get("hub.mode") == "subscribe"
        and params.get("hub.verify_token") == settings.whatsapp_verify_token
    ):
        return Response(content=params.get("hub.challenge"), media_type="text/plain")
    raise HTTPException(status_code=403, detail="Verification failed")


# ── Incoming messages ──────────────────────────────────────────────────────
@router.post("/webhook")
async def receive_message(request: Request):
    body = await request.json()

    # Meta sends test pings with no real messages
    entry = (body.get("entry") or [{}])[0]
    changes = (entry.get("changes") or [{}])[0]
    value = changes.get("value", {})
    messages = value.get("messages")

    if not messages:
        return {"status": "ok"}

    message = messages[0]
    meta_message_id = message.get("id")

    # Deduplicate — Meta sometimes delivers twice
    if meta_message_id and is_duplicate(meta_message_id):
        logger.info(f"Duplicate message ignored: {meta_message_id}")
        return {"status": "ok"}

    receiving_number_id = value.get("metadata", {}).get("phone_number_id")
    from_number = message.get("from")
    message_type = message.get("type", "text")

    logger.info(f"Message from {from_number} on number_id {receiving_number_id} | type={message_type}")

    # Resolve number role from DB
    number_role = _get_number_role(receiving_number_id)

    if number_role == "central":
        await handle_discovery(
            from_number=from_number,
            message=message,
            receiving_number_id=receiving_number_id,
            meta_message_id=meta_message_id,
        )
    elif number_role == "store":
        await handle_relay(
            from_number=from_number,
            message=message,
            receiving_number_id=receiving_number_id,
            meta_message_id=meta_message_id,
        )
    else:
        logger.warning(f"Unknown number_id: {receiving_number_id}")

    return {"status": "ok"}


def _get_number_role(phone_number_id: str) -> str | None:
    # Central number is identified by matching Meta's phone_number_id
    if phone_number_id == settings.central_number_id:
        return "central"

    client = get_client()
    result = (
        client.table("phone_numbers")
        .select("role")
        .eq("meta_number_id", phone_number_id)
        .maybe_single()
        .execute()
    )
    if result.data:
        return result.data["role"]
    return None
