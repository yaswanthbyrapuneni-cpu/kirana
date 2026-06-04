import json
import google.generativeai as genai
from app.config import settings
from app.utils.logger import get_logger

logger = get_logger(__name__)

genai.configure(api_key=settings.gemini_api_key)
_model = genai.GenerativeModel("gemini-2.5-flash")

_PROMPT_TEMPLATE = """You are a grocery order parser for kirana stores in Visakhapatnam, India.
Customers send orders in Telugu, English, or a mix of both (code-mixed).
Common Telugu words: biyyam=rice, palu=milk, nune=oil, pappu=dal, gudlu=eggs,
pindi=flour, uppu=salt, pachhi mirchi=green chilli, endu mirchi=red chilli.
Common Vizag slang: pampu=send/deliver, ledu=not available, iyyandi=please give,
entha=how much, same last time=repeat previous order.

Extract ALL items from the message as a structured list.
Return ONLY a valid JSON array, no explanation, no markdown. Format:
[{{"item": "<product name in English>", "quantity": "<amount with unit or null>"}}]

Examples:
Input: "rice 2kg palu rendu litre toor dal 1kg sunflower oil 1L pampu"
Output: [{{"item":"rice","quantity":"2kg"}},{{"item":"milk","quantity":"2L"}},{{"item":"toor dal","quantity":"1kg"}},{{"item":"sunflower oil","quantity":"1L"}}]

Input: "biyyam pampu, palu 2 packets, bread oka packet"
Output: [{{"item":"rice","quantity":null}},{{"item":"milk","quantity":"2 packets"}},{{"item":"bread","quantity":"1 packet"}}]

If the message is not an order or is unclear, return: []

Customer message: {message}"""


async def parse_order(customer_message: str) -> list[dict]:
    try:
        prompt = _PROMPT_TEMPLATE.format(message=customer_message)
        response = await _model.generate_content_async(
            prompt,
            generation_config=genai.GenerationConfig(
                temperature=0,
                max_output_tokens=500,
            ),
        )
        raw = response.text.strip()
        # Strip markdown code fences if Gemini adds them
        if raw.startswith("```"):
            raw = raw.split("```")[1]
            if raw.startswith("json"):
                raw = raw[4:]
        parsed = json.loads(raw.strip())
        if isinstance(parsed, list):
            return parsed
        return parsed.get("items", [])
    except Exception as e:
        logger.error(f"NLP parse failed: {e}")
        return []


def format_order_for_owner(items: list[dict], customer_phone: str, raw_message: str) -> str:
    if not items:
        return (
            f"📋 New Order!\n"
            f"Customer: {customer_phone}\n\n"
            f"Message: {raw_message}\n\n"
            f"Reply cheyyi — customer ki automatically vastundi."
        )

    item_lines = "\n".join(
        f"• {i['item'].title()}{' — ' + i['quantity'] if i.get('quantity') else ''}"
        for i in items
    )
    return (
        f"📋 New Order!\n"
        f"Customer: {customer_phone}\n\n"
        f"{item_lines}\n\n"
        f"Reply cheyyi — customer ki automatically vastundi."
    )
