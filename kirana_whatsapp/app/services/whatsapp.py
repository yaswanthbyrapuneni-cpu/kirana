import httpx
from app.config import settings
from app.utils.logger import get_logger

logger = get_logger(__name__)

_BASE_URL = "https://graph.facebook.com/v19.0"


async def send_text(phone_number_id: str, to: str, message: str) -> bool:
    url = f"{_BASE_URL}/{phone_number_id}/messages"
    payload = {
        "messaging_product": "whatsapp",
        "to": to,
        "type": "text",
        "text": {"body": message},
    }
    return await _post(url, payload)


async def send_text_with_buttons(
    phone_number_id: str,
    to: str,
    body: str,
    buttons: list[dict],  # [{"id": "yes", "title": "Yes"}, ...]
) -> bool:
    url = f"{_BASE_URL}/{phone_number_id}/messages"
    payload = {
        "messaging_product": "whatsapp",
        "to": to,
        "type": "interactive",
        "interactive": {
            "type": "button",
            "body": {"text": body},
            "action": {
                "buttons": [
                    {"type": "reply", "reply": {"id": b["id"], "title": b["title"]}}
                    for b in buttons
                ]
            },
        },
    }
    return await _post(url, payload)


async def mark_as_read(phone_number_id: str, message_id: str) -> bool:
    url = f"{_BASE_URL}/{phone_number_id}/messages"
    payload = {
        "messaging_product": "whatsapp",
        "status": "read",
        "message_id": message_id,
    }
    return await _post(url, payload)


async def _post(url: str, payload: dict) -> bool:
    headers = {
        "Authorization": f"Bearer {settings.whatsapp_access_token}",
        "Content-Type": "application/json",
    }
    async with httpx.AsyncClient(timeout=10) as client:
        try:
            response = await client.post(url, json=payload, headers=headers)
            if response.status_code != 200:
                logger.error(f"WhatsApp API error {response.status_code}: {response.text}")
                return False
            return True
        except Exception as e:
            logger.error(f"WhatsApp API call failed: {e}")
            return False
