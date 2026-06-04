# -*- coding: utf-8 -*-
"""Seed complete Sleep Studio WhatsApp flow based on AUTOMATION FLOW.pdf"""

import requests, json, os

TOKEN  = os.environ.get("SUPABASE_TOKEN", "")
REF    = os.environ.get("SUPABASE_PROJECT_REF", "tbfmturpclqponehhdjq")
OWNER  = "98d4f31c-001c-4036-a271-3b21e3a5c876"
FID    = "5ee57100-0001-0000-0000-000000000000"
HDRS   = {"Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json"}
URL    = f"https://api.supabase.com/v1/projects/{REF}/database/query"

def q(sql, label=""):
    r = requests.post(URL, headers=HDRS, json={"query": sql})
    status = "OK" if r.ok else f"ERR {r.status_code}: {r.text[:300]}"
    if label:
        print(f"  {label}: {status}")
    return r.ok

def upsert_node(nid, ntype, label, config):
    cfg = json.dumps(config, ensure_ascii=False).replace("'", "''")
    return q(
        f"INSERT INTO public.flow_nodes (id,flow_id,owner_id,node_type,label,config) "
        f"VALUES ('{nid}','{FID}','{OWNER}','{ntype}','{label}','{cfg}'::jsonb) "
        f"ON CONFLICT (id) DO UPDATE SET node_type=EXCLUDED.node_type, label=EXCLUDED.label, config=EXCLUDED.config, updated_at=now()",
        label
    )

def edge(src, tgt, ctype, cval, pri, fallback):
    fb = "true" if fallback else "false"
    return q(
        f"INSERT INTO public.flow_edges "
        f"(id,flow_id,owner_id,source_node_id,target_node_id,condition_type,condition_value,priority,is_fallback) "
        f"VALUES (gen_random_uuid(),'{FID}','{OWNER}','{src}','{tgt}','{ctype}','{cval}',{pri},{fb})"
    )

def trigger(ttype, tval, pri):
    return q(
        f"INSERT INTO public.flow_triggers "
        f"(id,flow_id,owner_id,trigger_type,trigger_value,priority,is_active) "
        f"VALUES (gen_random_uuid(),'{FID}','{OWNER}','{ttype}','{tval}',{pri},true)"
    )

# ── Node IDs ──────────────────────────────────────────────────────────────────
N = {
    "welcome":       "5ee57100-0001-0000-0000-000000000001",
    "new_purchase":  "5ee57100-0001-0000-0000-000000000002",
    "home_list":     "5ee57100-0001-0000-0000-000000000003",
    "office_list":   "5ee57100-0001-0000-0000-000000000004",
    "service":       "5ee57100-0001-0000-0000-000000000005",
    "mattress_list": "5ee57100-0001-0000-0000-000000000006",
    "ask_desc":      "5ee57100-0001-0000-0000-000000000007",
    "cap_desc":      "5ee57100-0001-0000-0000-000000000008",
    "ask_photo":     "5ee57100-0001-0000-0000-000000000009",
    "cap_photo":     "5ee57100-0001-0000-0000-000000000010",
    "ack_photo":     "5ee57100-0001-0000-0000-000000000011",
    "cap_address":   "5ee57100-0001-0000-0000-000000000012",
    "svc_thanks":    "5ee57100-0001-0000-0000-000000000013",
    "buy_thanks":    "5ee57100-0001-0000-0000-000000000014",
    "end":           "5ee57100-0001-0000-0000-000000000015",
}

print("=== Sleep Studio Flow Seed ===\n")

# ── Expire active sessions so we can clean up ──────────────────────────────────
print("Expiring active sessions...")
q(f"UPDATE public.flow_sessions SET status='expired', updated_at=now() WHERE flow_id='{FID}' AND status IN ('active','handoff')", "expire_sessions")

# ── Clean up edges and triggers (nodes stay, we'll upsert) ────────────────────
print("Cleaning edges & triggers...")
q(f"DELETE FROM public.flow_triggers WHERE flow_id='{FID}'", "triggers")
q(f"DELETE FROM public.flow_edges    WHERE flow_id='{FID}'", "edges")

# Remove old nodes that no longer exist in new design (13 old nodes → now 15, just upsert all)
# Delete nodes NOT in new set (old nodes 13 = svc_thanks was at id ...000013, now ...000013 is svc_thanks still)
# Nothing to drop — we reuse same IDs except restructure content

# ── Ensure flow record exists ──────────────────────────────────────────────────
print("\nEnsuring flow record...")
q(
    f"INSERT INTO public.flows (id,owner_id,name,status,version) "
    f"VALUES ('{FID}','{OWNER}','Sleep Studio Main Flow','published',1) "
    f"ON CONFLICT (id) DO UPDATE SET name='Sleep Studio Main Flow', status='published', updated_at=now()",
    "flow"
)

# ── Upsert nodes ──────────────────────────────────────────────────────────────
print("\nUpserting nodes...")

upsert_node(N["welcome"], "message", "Welcome", {
    "text": "👋 Welcome to *Sleep Studio Furniture* – Chandrasekharpur! 🛋️\n\nWe are delighted to have you here.\n\nHow can we help you today?",
    "buttons": [
        {"id": "new_purchase", "title": "🛒 New Purchase"},
        {"id": "service",      "title": "🛠 Service/Complain"},
    ]
})

upsert_node(N["new_purchase"], "message", "New Purchase", {
    "text": "🛒 *New Purchase*\n\nGreat! What category are you looking for?",
    "buttons": [
        {"id": "home",   "title": "🏠 Home Furniture"},
        {"id": "office", "title": "🏢 Office Furniture"},
    ]
})

upsert_node(N["home_list"], "message", "Home List", {
    "text": "🏠 *Home Furniture*\n\nPlease select a category:",
    "list_button_text": "Browse Categories",
    "buttons": [
        {"id": "bed",      "title": "Bed"},
        {"id": "sofa",     "title": "Sofa"},
        {"id": "dining",   "title": "Dining"},
        {"id": "wardrobe", "title": "Wardrobe"},
        {"id": "tv_unit",  "title": "TV Unit"},
        {"id": "rack",     "title": "Multipurpose Rack/Shoe Rack"},
    ]
})

upsert_node(N["office_list"], "message", "Office List", {
    "text": "🏢 *Office Furniture*\n\nPlease select a category:",
    "list_button_text": "Browse Categories",
    "buttons": [
        {"id": "office_table",     "title": "Office Table"},
        {"id": "chairs",           "title": "Chairs"},
        {"id": "office_furniture", "title": "Office Furniture"},
    ]
})

upsert_node(N["service"], "message", "Service/Complain", {
    "text": "🛠 *Service / Complain*\n\nPlease select the type of service:",
    "buttons": [
        {"id": "mattress", "title": "Mattress"},
        {"id": "assembly", "title": "New Assembly"},
        {"id": "complain", "title": "Type of Complain"},
    ]
})

upsert_node(N["mattress_list"], "message", "Mattress List", {
    "text": "🛏 *Mattress Service*\n\nPlease select your mattress type:",
    "list_button_text": "Select Type",
    "buttons": [
        {"id": "ortho",  "title": "Ortho Mattress"},
        {"id": "foam",   "title": "Foam Mattress"},
        {"id": "coir",   "title": "Coir Mattress"},
        {"id": "spring", "title": "Spring Mattress"},
        {"id": "hotel",  "title": "Hotel Mattress"},
    ]
})

upsert_node(N["ask_desc"], "message", "Ask Description", {
    "text": "📝 Thank you for reaching out!\n\nCould you please *describe your request in detail*?\n_(e.g. type of issue, product details, etc.)_"
})

upsert_node(N["cap_desc"], "input", "Capture Description", {
    "store_as": "service_description"
})

upsert_node(N["ask_photo"], "message", "Ask Photo", {
    "text": "📸 Got it! Thank you for the details.\n\nCould you please *share a photo* of the item? This helps our team prepare better."
})

upsert_node(N["cap_photo"], "input", "Capture Photo", {
    "store_as": "customer_photo"
})

upsert_node(N["ack_photo"], "message", "Ack Photo", {
    "text": "✅ *Thanks for sharing!* We have received your photo.\n\nNow, please share your *complete address* (including area and city) so our team can visit you."
})

upsert_node(N["cap_address"], "input", "Capture Address", {
    "store_as": "customer_address"
})

upsert_node(N["svc_thanks"], "message", "Service Thanks", {
    "text": "🙏 *Thank you!*\n\nYour service request has been successfully registered. Our *service agent will contact you shortly* to schedule a visit.\n\nWe appreciate your trust in Sleep Studio! 😊"
})

upsert_node(N["buy_thanks"], "message", "Purchase Thanks", {
    "text": "✅ Great choice!\n\nOur *sales agent will contact you shortly* with pricing, availability, and further details.\n\nThank you for choosing Sleep Studio Furniture! 😊"
})

upsert_node(N["end"], "end", "End", {
    "farewell_message": ""
})

# ── Set entry node ─────────────────────────────────────────────────────────────
print("\nSetting entry node...")
q(f"UPDATE public.flows SET entry_node_id='{N['welcome']}' WHERE id='{FID}'", "entry_node")

# ── Edges (no self-loop fallbacks = no cycle kills) ───────────────────────────
print("\nInserting edges...")

# Welcome — no fallback loop (session stays at welcome node if invalid input)
edge(N["welcome"],       N["new_purchase"],  "equals", "new purchase",     1, False)
edge(N["welcome"],       N["service"],       "equals", "servicecomplain",  2, False)

# New Purchase → Home / Office
edge(N["new_purchase"],  N["home_list"],     "equals", "home furniture",   1, False)
edge(N["new_purchase"],  N["office_list"],   "equals", "office furniture", 2, False)

# Home / Office → buy_thanks (any list selection)
edge(N["home_list"],     N["buy_thanks"],    "always", "", 99, True)
edge(N["office_list"],   N["buy_thanks"],    "always", "", 99, True)

# Service/Complain
edge(N["service"],       N["mattress_list"], "equals", "mattress",         1, False)
edge(N["service"],       N["ask_desc"],      "equals", "new assembly",     2, False)
edge(N["service"],       N["ask_desc"],      "equals", "type of complain", 3, False)

# Mattress type selected → ask_desc
edge(N["mattress_list"], N["ask_desc"],      "always", "", 99, True)

# Common service flow
edge(N["ask_desc"],      N["cap_desc"],      "always", "", 1, True)
edge(N["cap_desc"],      N["ask_photo"],     "always", "", 1, True)
edge(N["ask_photo"],     N["cap_photo"],     "always", "", 1, True)
edge(N["cap_photo"],     N["ack_photo"],     "always", "", 1, True)
edge(N["ack_photo"],     N["cap_address"],   "always", "", 1, True)
edge(N["cap_address"],   N["svc_thanks"],    "always", "", 1, True)
edge(N["svc_thanks"],    N["end"],           "always", "", 1, True)
edge(N["buy_thanks"],    N["end"],           "always", "", 1, True)

# ── Triggers ──────────────────────────────────────────────────────────────────
print("\nInserting triggers...")
trigger("keyword", "hi",    1)
trigger("keyword", "hello", 2)
trigger("keyword", "menu",  3)
trigger("default", "",      99)

# ── Verify ────────────────────────────────────────────────────────────────────
print("\nVerifying...")
r = requests.post(URL, headers=HDRS, json={"query":
    f"SELECT "
    f"(SELECT COUNT(*) FROM public.flow_nodes    WHERE flow_id='{FID}') AS nodes,"
    f"(SELECT COUNT(*) FROM public.flow_edges    WHERE flow_id='{FID}') AS edges,"
    f"(SELECT COUNT(*) FROM public.flow_triggers WHERE flow_id='{FID}') AS triggers,"
    f"(SELECT entry_node_id FROM public.flows WHERE id='{FID}') AS entry_node"
})
print(f"  {r.json()}")
print("\n=== Done ===")
