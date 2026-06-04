from app.db.client import get_client
from app.utils.logger import get_logger

logger = get_logger(__name__)


def log_message(
    direction: str,
    from_number: str,
    to_number: str,
    body: str,
    message_type: str = "text",
    store_id: str | None = None,
    customer_phone: str | None = None,
    meta_message_id: str | None = None,
) -> None:
    client = get_client()
    try:
        client.table("conversations").insert({
            "direction": direction,
            "from_number": from_number,
            "to_number": to_number,
            "message_type": message_type,
            "body": body,
            "store_id": store_id,
            "customer_phone": customer_phone,
            "meta_message_id": meta_message_id,
        }).execute()
    except Exception as e:
        # Duplicate meta_message_id — already processed
        logger.warning(f"Could not log message {meta_message_id}: {e}")


def is_duplicate(meta_message_id: str) -> bool:
    client = get_client()
    result = (
        client.table("conversations")
        .select("id")
        .eq("meta_message_id", meta_message_id)
        .limit(1)
        .execute()
    )
    return bool(result.data)
