# -*- coding: utf-8 -*-
"""Seed Sleep Studio flow in Simple Builder compatible format (message/input/end nodes only)."""

import requests, json, os

TOKEN = os.environ.get("SUPABASE_TOKEN", "")
REF   = os.environ.get("SUPABASE_PROJECT_REF", "tbfmturpclqponehhdjq")
OWNER = "98d4f31c-001c-4036-a271-3b21e3a5c876"
FID   = "7ee57100-0001-0000-0000-000000000000"
HDRS  = {"Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json"}
URL   = f"https://api.supabase.com/v1/projects/{REF}/database/query"

def q(sql, label=""):
    r = requests.post(URL, headers=HDRS, json={"query": sql})
    status = "OK" if r.ok else f"ERR {r.status_code}: {r.text[:300]}"
    if label:
        print(f"  {label}: {status}")
    return r.ok

def upsert_node(nid, ntype, label, config, px=200, py=150):
    cfg = json.dumps(config, ensure_ascii=False).replace("'", "''")
    return q(
        f"INSERT INTO public.flow_nodes (id,flow_id,owner_id,node_type,label,config,position_x,position_y) "
        f"VALUES ('{nid}','{FID}','{OWNER}','{ntype}','{label}','{cfg}'::jsonb,{px},{py}) "
        f"ON CONFLICT (id) DO UPDATE SET node_type=EXCLUDED.node_type, label=EXCLUDED.label, "
        f"config=EXCLUDED.config, position_x=EXCLUDED.position_x, position_y=EXCLUDED.position_y, updated_at=now()",
        label
    )

def edge(src, tgt, ctype, cval, pri):
    cval_esc = cval.replace("'", "''")
    return q(
        f"INSERT INTO public.flow_edges "
        f"(id,flow_id,owner_id,source_node_id,target_node_id,condition_type,condition_value,priority,is_fallback) "
        f"VALUES (gen_random_uuid(),'{FID}','{OWNER}','{src}','{tgt}','{ctype}','{cval_esc}',{pri},false)"
    )

def trigger(tval, tgt, pri):
    return q(
        f"INSERT INTO public.flow_triggers "
        f"(id,flow_id,owner_id,trigger_type,trigger_value,target_node_id,priority,is_active) "
        f"VALUES (gen_random_uuid(),'{FID}','{OWNER}','keyword','{tval}','{tgt}',{pri},true)"
    )

N = {
    "welcome":       "7ee57100-0001-0000-0000-000000000001",
    "new_purchase":  "7ee57100-0001-0000-0000-000000000002",
    "home_list":     "7ee57100-0001-0000-0000-000000000003",
    "office_list":   "7ee57100-0001-0000-0000-000000000004",
    "buy_thanks":    "7ee57100-0001-0000-0000-000000000005",
    "service":       "7ee57100-0001-0000-0000-000000000006",
    "mattress_list": "7ee57100-0001-0000-0000-000000000007",
    "ask_desc":      "7ee57100-0001-0000-0000-000000000008",
    "ask_photo":     "7ee57100-0001-0000-0000-000000000009",
    "ask_address":   "7ee57100-0001-0000-0000-000000000010",
    "svc_thanks":    "7ee57100-0001-0000-0000-000000000011",
    "end":           "7ee57100-0001-0000-0000-000000000012",
}

print("=== Sleep Studio Simple Builder Flow Seed ===\n")

print("Expiring sessions & cleaning...")
q(f"UPDATE public.flow_sessions SET status='expired', updated_at=now() WHERE flow_id='{FID}' AND status IN ('active','handoff')", "sessions")
q(f"DELETE FROM public.flow_triggers WHERE flow_id='{FID}'", "triggers")
q(f"DELETE FROM public.flow_edges    WHERE flow_id='{FID}'", "edges")
q(f"DELETE FROM public.flow_nodes    WHERE flow_id='{FID}'", "nodes")

print("\nEnsuring flow record...")
q(
    f"INSERT INTO public.flows (id,owner_id,name,status,version) "
    f"VALUES ('{FID}','{OWNER}','Sleep Studio Main Flow','published',1) "
    f"ON CONFLICT (id) DO UPDATE SET name='Sleep Studio Main Flow', status='published', updated_at=now()",
    "flow"
)

print("\nUpserting nodes...")

upsert_node(N["welcome"], "message", "Welcome", {
    "text": "👋 Welcome to *Sleep Studio Furniture* – Chandrasekharpur! 🛋️\n\nWe are delighted to have you here.\n\nHow can we help you today?",
    "buttons": [
        {"id": "new_purchase", "title": "🛒 New Purchase"},
        {"id": "service",      "title": "🛠 Service/Complain"},
    ]
}, 200, 150)

upsert_node(N["new_purchase"], "message", "New Purchase", {
    "text": "🛒 *New Purchase*\n\nGreat! What category are you looking for?",
    "buttons": [
        {"id": "home",   "title": "🏠 Home Furniture"},
        {"id": "office", "title": "🏢 Office Furniture"},
    ]
}, 200, 300)

upsert_node(N["home_list"], "message", "Home Furniture", {
    "text": "🏠 *Home Furniture*\n\nPlease select a category:",
    "list_button_text": "Browse Categories",
    "buttons": [
        {"id": "bed",      "title": "Bed"},
        {"id": "sofa",     "title": "Sofa"},
        {"id": "dining",   "title": "Dining"},
        {"id": "wardrobe", "title": "Wardrobe"},
        {"id": "tv_unit",  "title": "TV Unit"},
        {"id": "rack",     "title": "Multipurpose Rack"},
    ]
}, 0, 450)

upsert_node(N["office_list"], "message", "Office Furniture", {
    "text": "🏢 *Office Furniture*\n\nPlease select a category:",
    "buttons": [
        {"id": "office_table", "title": "Office Table"},
        {"id": "chairs",       "title": "Chairs"},
        {"id": "office_furn",  "title": "Office Furniture"},
    ]
}, 400, 450)

upsert_node(N["buy_thanks"], "message", "Purchase Thanks", {
    "text": "✅ Great choice!\n\nOur *sales agent will contact you shortly* with pricing, availability, and further details.\n\nThank you for choosing Sleep Studio Furniture! 😊"
}, 200, 600)

upsert_node(N["service"], "message", "Service/Complain", {
    "text": "🛠 *Service / Complain*\n\nPlease select the type of service:",
    "buttons": [
        {"id": "mattress", "title": "Mattress"},
        {"id": "assembly", "title": "New Assembly"},
        {"id": "complain", "title": "Type of Complain"},
    ]
}, 650, 300)

upsert_node(N["mattress_list"], "message", "Mattress Type", {
    "text": "🛏 *Mattress Service*\n\nPlease select your mattress type:",
    "list_button_text": "Select Type",
    "buttons": [
        {"id": "ortho",  "title": "Ortho Mattress"},
        {"id": "foam",   "title": "Foam Mattress"},
        {"id": "coir",   "title": "Coir Mattress"},
        {"id": "spring", "title": "Spring Mattress"},
        {"id": "hotel",  "title": "Hotel Mattress"},
    ]
}, 650, 450)

# input nodes — prompt field is displayed + waits for customer reply
upsert_node(N["ask_desc"], "input", "Ask Description", {
    "prompt": "📝 Thank you for reaching out!\n\nCould you please *describe your request in detail*?\n_(e.g. type of issue, product details, etc.)_",
    "store_as": "service_description",
    "variable": "service_description",
    "timeout_secs": 300,
}, 650, 600)

upsert_node(N["ask_photo"], "input", "Ask Photo", {
    "prompt": "📸 Got it! Thank you for the details.\n\nCould you please *share a photo* of the item? This helps our team prepare better.",
    "store_as": "customer_photo",
    "variable": "customer_photo",
    "timeout_secs": 300,
}, 650, 750)

upsert_node(N["ask_address"], "input", "Ask Address", {
    "prompt": "✅ *Thanks for sharing!* We have received your photo.\n\nNow, please share your *complete address* (including area and city) so our team can visit you.",
    "store_as": "customer_address",
    "variable": "customer_address",
    "timeout_secs": 300,
}, 650, 900)

upsert_node(N["svc_thanks"], "message", "Service Thanks", {
    "text": "🙏 *Thank you!*\n\nYour service request has been successfully registered. Our *service agent will contact you shortly* to schedule a visit.\n\nWe appreciate your trust in Sleep Studio! 😊"
}, 650, 1050)

upsert_node(N["end"], "end", "End", {"farewell_message": ""}, 400, 1200)

print("\nSetting entry node...")
q(f"UPDATE public.flows SET entry_node_id='{N['welcome']}' WHERE id='{FID}'", "entry_node")

print("\nInserting edges...")

# welcome → branches
edge(N["welcome"], N["new_purchase"], "equals", "🛒 New Purchase",    1)
edge(N["welcome"], N["service"],      "equals", "🛠 Service/Complain", 2)

# new_purchase → branches
edge(N["new_purchase"], N["home_list"],   "equals", "🏠 Home Furniture",  1)
edge(N["new_purchase"], N["office_list"], "equals", "🏢 Office Furniture", 2)

# home_list → buy_thanks (one edge per list item)
for i, title in enumerate(["Bed", "Sofa", "Dining", "Wardrobe", "TV Unit", "Multipurpose Rack"], 1):
    edge(N["home_list"], N["buy_thanks"], "equals", title, i)

# office_list → buy_thanks
for i, title in enumerate(["Office Table", "Chairs", "Office Furniture"], 1):
    edge(N["office_list"], N["buy_thanks"], "equals", title, i)

# buy_thanks → end
edge(N["buy_thanks"], N["end"], "always", "", 1)

# service → branches
edge(N["service"], N["mattress_list"], "equals", "Mattress",        1)
edge(N["service"], N["ask_desc"],      "equals", "New Assembly",     2)
edge(N["service"], N["ask_desc"],      "equals", "Type of Complain", 3)

# mattress_list → ask_desc (one edge per list item)
for i, title in enumerate(["Ortho Mattress", "Foam Mattress", "Coir Mattress", "Spring Mattress", "Hotel Mattress"], 1):
    edge(N["mattress_list"], N["ask_desc"], "equals", title, i)

# service flow (linear)
edge(N["ask_desc"],    N["ask_photo"],   "always", "", 1)
edge(N["ask_photo"],   N["ask_address"], "always", "", 1)
edge(N["ask_address"], N["svc_thanks"],  "always", "", 1)
edge(N["svc_thanks"],  N["end"],         "always", "", 1)

print("\nInserting triggers...")
trigger("hi",    N["welcome"], 1)
trigger("hello", N["welcome"], 2)
trigger("menu",  N["welcome"], 3)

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
