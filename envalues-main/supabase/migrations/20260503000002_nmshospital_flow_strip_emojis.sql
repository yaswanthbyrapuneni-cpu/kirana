-- NMS Hospital flow: strip emojis from button titles and edge condition_values
-- Root cause: normalize() strips emojis from inbound but normalizeComparable() did not.
-- Fixed in edge-evaluator.ts. This migration also cleans the DB for consistency.

DO $$
DECLARE
  v_flow_id_1 uuid := 'b2b60001-0001-0000-0000-000000000001';
  v_flow_id_2 uuid := 'b2b60002-0001-0000-0000-000000000001';
BEGIN

-- ── Update edge condition_values (both flows) ─────────────────────────────────
UPDATE flow_edges SET condition_value = 'Book Appointment'  WHERE condition_value = '📅 Book Appointment' AND flow_id IN (v_flow_id_1, v_flow_id_2);
UPDATE flow_edges SET condition_value = 'Our Services'      WHERE condition_value = '🩺 Our Services'      AND flow_id IN (v_flow_id_1, v_flow_id_2);
UPDATE flow_edges SET condition_value = 'Emergency Contact' WHERE condition_value = '🚨 Emergency Contact'  AND flow_id IN (v_flow_id_1, v_flow_id_2);
UPDATE flow_edges SET condition_value = 'Main Menu'         WHERE condition_value = '🏠 Main Menu'          AND flow_id IN (v_flow_id_1, v_flow_id_2);

-- ── Update button titles in flow_nodes config (both flows) ────────────────────

-- Welcome node (flow 1)
UPDATE flow_nodes SET config = jsonb_set(config, '{buttons}', '[
  {"id": "btn_appt", "title": "Book Appointment"},
  {"id": "btn_svc",  "title": "Our Services"},
  {"id": "btn_emer", "title": "Emergency Contact"}
]'::jsonb) WHERE id = 'b2b60001-0001-0000-0000-000000000003';

-- Book Appointment node (flow 1)
UPDATE flow_nodes SET config = jsonb_set(config, '{buttons}', '[
  {"id": "btn_menu", "title": "Main Menu"}
]'::jsonb) WHERE id = 'b2b60001-0001-0000-0000-000000000004';

-- Our Services node (flow 1)
UPDATE flow_nodes SET config = jsonb_set(config, '{buttons}', '[
  {"id": "btn_appt", "title": "Book Appointment"},
  {"id": "btn_menu", "title": "Main Menu"}
]'::jsonb) WHERE id = 'b2b60001-0001-0000-0000-000000000005';

-- Welcome node (flow 2)
UPDATE flow_nodes SET config = jsonb_set(config, '{buttons}', '[
  {"id": "btn_appt", "title": "Book Appointment"},
  {"id": "btn_svc",  "title": "Our Services"},
  {"id": "btn_emer", "title": "Emergency Contact"}
]'::jsonb) WHERE id = 'b2b60002-0001-0000-0000-000000000003';

-- Book Appointment node (flow 2)
UPDATE flow_nodes SET config = jsonb_set(config, '{buttons}', '[
  {"id": "btn_menu", "title": "Main Menu"}
]'::jsonb) WHERE id = 'b2b60002-0001-0000-0000-000000000004';

-- Our Services node (flow 2)
UPDATE flow_nodes SET config = jsonb_set(config, '{buttons}', '[
  {"id": "btn_appt", "title": "Book Appointment"},
  {"id": "btn_menu", "title": "Main Menu"}
]'::jsonb) WHERE id = 'b2b60002-0001-0000-0000-000000000005';

END $$;
