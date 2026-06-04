-- NMS Hospital — WhatsApp Patient Services Flow (seed data)
-- Owners: 097882e5-de20-4bef-b318-6b4f29f7eda0 + efff31af-621b-44b5-b1ad-131207e3a9ff
--         (both rows for nmshospital2020@gmail.com)
--
-- Node UUIDs (owner-1 prefix b2b60001, owner-2 prefix b2b60002):
--   flow        : b2b6000X-0001-0000-0000-000000000001
--   start       : b2b6000X-0001-0000-0000-000000000002
--   welcome     : b2b6000X-0001-0000-0000-000000000003
--   appointment : b2b6000X-0001-0000-0000-000000000004
--   services    : b2b6000X-0001-0000-0000-000000000005
--   emergency   : b2b6000X-0001-0000-0000-000000000006
--   end         : b2b6000X-0001-0000-0000-000000000007

DO $$
BEGIN

-- ════════════════════════════════════════════════════════════════════════════
-- OWNER 1  (097882e5-de20-4bef-b318-6b4f29f7eda0)
-- ════════════════════════════════════════════════════════════════════════════

DELETE FROM flow_sessions WHERE owner_id = '097882e5-de20-4bef-b318-6b4f29f7eda0';
DELETE FROM flows          WHERE owner_id = '097882e5-de20-4bef-b318-6b4f29f7eda0';

INSERT INTO flows (id, owner_id, name, status, entry_node_id, created_at, updated_at)
VALUES (
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'NMS Hospital - Patient Services',
  'published',
  NULL, now(), now()
);

INSERT INTO flow_nodes (id, flow_id, owner_id, node_type, label, config, position_x, position_y)
VALUES

( 'b2b60001-0001-0000-0000-000000000002',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'start', 'Start', '{}', 0, 0 ),

( 'b2b60001-0001-0000-0000-000000000003',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Welcome',
  ($j${"text":"🏥 Welcome to *NMS Hospital!*\n\nWe are here to care for you 24/7 ❤️\n\nHow can we help you today?","buttons":[{"id":"btn_appt","title":"📅 Book Appointment"},{"id":"btn_svc","title":"🩺 Our Services"},{"id":"btn_emer","title":"🚨 Emergency Contact"}]}$j$)::jsonb,
  200, 150 ),

( 'b2b60001-0001-0000-0000-000000000004',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Book Appointment',
  ($j${"text":"📅 *Book an Appointment*\n\nTo schedule a consultation, please call us or visit:\n\n📞 +91-XXXXXXXXXX\n🌐 nmshospital.com\n🕐 Mon–Sat: 8 AM – 8 PM\n\nOur staff will confirm your appointment within 2 hours! ✅","buttons":[{"id":"btn_menu","title":"🏠 Main Menu"}]}$j$)::jsonb,
  600, 300 ),

( 'b2b60001-0001-0000-0000-000000000005',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Our Services',
  ($j${"text":"🩺 *Our Specialities*\n\n🫀 Cardiology\n🧠 Neurology\n🦴 Orthopaedics\n👶 Paediatrics\n🤰 Gynaecology\n👁️ Ophthalmology\n🦷 Dental Care\n🧪 Pathology & Diagnostics\n\nAll departments available Mon–Sat. 24/7 emergency care always open.","buttons":[{"id":"btn_appt","title":"📅 Book Appointment"},{"id":"btn_menu","title":"🏠 Main Menu"}]}$j$)::jsonb,
  200, 300 ),

( 'b2b60001-0001-0000-0000-000000000006',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Emergency Contact',
  ($j${"text":"🚨 *Emergency? We Are Here!*\n\nCall our 24/7 emergency line immediately:\n\n📞 Emergency: +91-XXXXXXXXXX\n🚑 Ambulance: +91-XXXXXXXXXX\n\n📍 NMS Hospital,\n   [Your Address Here]\n\nDo NOT wait — call now! ❤️"}$j$)::jsonb,
  -200, 300 ),

( 'b2b60001-0001-0000-0000-000000000007',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'end', 'End',
  ($j${"farewell_message":"🙏 Thank you for choosing *NMS Hospital!*\n\nYour health is our priority. Stay safe and take care! 💙\n\nType *hi* anytime to reach us again."}$j$)::jsonb,
  200, 500 );

UPDATE flows SET entry_node_id = 'b2b60001-0001-0000-0000-000000000002'
  WHERE id = 'b2b60001-0001-0000-0000-000000000001';

INSERT INTO flow_edges
  (id, flow_id, owner_id, source_node_id, target_node_id,
   condition_type, condition_value, condition_variable, condition_expression,
   is_fallback, priority, label)
VALUES
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000002', 'b2b60001-0001-0000-0000-000000000003',
  'always', NULL, NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000003', 'b2b60001-0001-0000-0000-000000000004',
  'equals', '📅 Book Appointment', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000003', 'b2b60001-0001-0000-0000-000000000005',
  'equals', '🩺 Our Services', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000003', 'b2b60001-0001-0000-0000-000000000006',
  'equals', '🚨 Emergency Contact', NULL, NULL, false, 2, NULL ),
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000004', 'b2b60001-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000005', 'b2b60001-0001-0000-0000-000000000004',
  'equals', '📅 Book Appointment', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000005', 'b2b60001-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000006', 'b2b60001-0001-0000-0000-000000000007',
  'always', NULL, NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000004', 'b2b60001-0001-0000-0000-000000000007',
  'always', NULL, NULL, NULL, false, 1, NULL );

INSERT INTO flow_triggers
  (id, owner_id, flow_id, target_node_id, trigger_type, trigger_value, priority, is_active)
VALUES
( gen_random_uuid(), '097882e5-de20-4bef-b318-6b4f29f7eda0', 'b2b60001-0001-0000-0000-000000000001',
  'b2b60001-0001-0000-0000-000000000003', 'keyword', 'hi',          0, true ),
( gen_random_uuid(), '097882e5-de20-4bef-b318-6b4f29f7eda0', 'b2b60001-0001-0000-0000-000000000001',
  'b2b60001-0001-0000-0000-000000000003', 'keyword', 'hello',       1, true ),
( gen_random_uuid(), '097882e5-de20-4bef-b318-6b4f29f7eda0', 'b2b60001-0001-0000-0000-000000000001',
  'b2b60001-0001-0000-0000-000000000003', 'keyword', 'start',       2, true ),
( gen_random_uuid(), '097882e5-de20-4bef-b318-6b4f29f7eda0', 'b2b60001-0001-0000-0000-000000000001',
  'b2b60001-0001-0000-0000-000000000003', 'keyword', 'menu',        3, true ),
( gen_random_uuid(), '097882e5-de20-4bef-b318-6b4f29f7eda0', 'b2b60001-0001-0000-0000-000000000001',
  'b2b60001-0001-0000-0000-000000000003', 'keyword', 'appointment', 4, true ),
( gen_random_uuid(), '097882e5-de20-4bef-b318-6b4f29f7eda0', 'b2b60001-0001-0000-0000-000000000001',
  'b2b60001-0001-0000-0000-000000000003', 'keyword', 'hospital',    5, true );


-- ════════════════════════════════════════════════════════════════════════════
-- OWNER 2  (efff31af-621b-44b5-b1ad-131207e3a9ff)
-- ════════════════════════════════════════════════════════════════════════════

DELETE FROM flow_sessions WHERE owner_id = 'efff31af-621b-44b5-b1ad-131207e3a9ff';
DELETE FROM flows          WHERE owner_id = 'efff31af-621b-44b5-b1ad-131207e3a9ff';

INSERT INTO flows (id, owner_id, name, status, entry_node_id, created_at, updated_at)
VALUES (
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'NMS Hospital - Patient Services',
  'published',
  NULL, now(), now()
);

INSERT INTO flow_nodes (id, flow_id, owner_id, node_type, label, config, position_x, position_y)
VALUES

( 'b2b60002-0001-0000-0000-000000000002',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'start', 'Start', '{}', 0, 0 ),

( 'b2b60002-0001-0000-0000-000000000003',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'message', 'Welcome',
  ($j${"text":"🏥 Welcome to *NMS Hospital!*\n\nWe are here to care for you 24/7 ❤️\n\nHow can we help you today?","buttons":[{"id":"btn_appt","title":"📅 Book Appointment"},{"id":"btn_svc","title":"🩺 Our Services"},{"id":"btn_emer","title":"🚨 Emergency Contact"}]}$j$)::jsonb,
  200, 150 ),

( 'b2b60002-0001-0000-0000-000000000004',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'message', 'Book Appointment',
  ($j${"text":"📅 *Book an Appointment*\n\nTo schedule a consultation, please call us or visit:\n\n📞 +91-XXXXXXXXXX\n🌐 nmshospital.com\n🕐 Mon–Sat: 8 AM – 8 PM\n\nOur staff will confirm your appointment within 2 hours! ✅","buttons":[{"id":"btn_menu","title":"🏠 Main Menu"}]}$j$)::jsonb,
  600, 300 ),

( 'b2b60002-0001-0000-0000-000000000005',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'message', 'Our Services',
  ($j${"text":"🩺 *Our Specialities*\n\n🫀 Cardiology\n🧠 Neurology\n🦴 Orthopaedics\n👶 Paediatrics\n🤰 Gynaecology\n👁️ Ophthalmology\n🦷 Dental Care\n🧪 Pathology & Diagnostics\n\nAll departments available Mon–Sat. 24/7 emergency care always open.","buttons":[{"id":"btn_appt","title":"📅 Book Appointment"},{"id":"btn_menu","title":"🏠 Main Menu"}]}$j$)::jsonb,
  200, 300 ),

( 'b2b60002-0001-0000-0000-000000000006',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'message', 'Emergency Contact',
  ($j${"text":"🚨 *Emergency? We Are Here!*\n\nCall our 24/7 emergency line immediately:\n\n📞 Emergency: +91-XXXXXXXXXX\n🚑 Ambulance: +91-XXXXXXXXXX\n\n📍 NMS Hospital,\n   [Your Address Here]\n\nDo NOT wait — call now! ❤️"}$j$)::jsonb,
  -200, 300 ),

( 'b2b60002-0001-0000-0000-000000000007',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'end', 'End',
  ($j${"farewell_message":"🙏 Thank you for choosing *NMS Hospital!*\n\nYour health is our priority. Stay safe and take care! 💙\n\nType *hi* anytime to reach us again."}$j$)::jsonb,
  200, 500 );

UPDATE flows SET entry_node_id = 'b2b60002-0001-0000-0000-000000000002'
  WHERE id = 'b2b60002-0001-0000-0000-000000000001';

INSERT INTO flow_edges
  (id, flow_id, owner_id, source_node_id, target_node_id,
   condition_type, condition_value, condition_variable, condition_expression,
   is_fallback, priority, label)
VALUES
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000002', 'b2b60002-0001-0000-0000-000000000003',
  'always', NULL, NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000003', 'b2b60002-0001-0000-0000-000000000004',
  'equals', '📅 Book Appointment', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000003', 'b2b60002-0001-0000-0000-000000000005',
  'equals', '🩺 Our Services', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000003', 'b2b60002-0001-0000-0000-000000000006',
  'equals', '🚨 Emergency Contact', NULL, NULL, false, 2, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000004', 'b2b60002-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000005', 'b2b60002-0001-0000-0000-000000000004',
  'equals', '📅 Book Appointment', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000005', 'b2b60002-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000006', 'b2b60002-0001-0000-0000-000000000007',
  'always', NULL, NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000004', 'b2b60002-0001-0000-0000-000000000007',
  'always', NULL, NULL, NULL, false, 1, NULL );

INSERT INTO flow_triggers
  (id, owner_id, flow_id, target_node_id, trigger_type, trigger_value, priority, is_active)
VALUES
( gen_random_uuid(), 'efff31af-621b-44b5-b1ad-131207e3a9ff', 'b2b60002-0001-0000-0000-000000000001',
  'b2b60002-0001-0000-0000-000000000003', 'keyword', 'hi',          0, true ),
( gen_random_uuid(), 'efff31af-621b-44b5-b1ad-131207e3a9ff', 'b2b60002-0001-0000-0000-000000000001',
  'b2b60002-0001-0000-0000-000000000003', 'keyword', 'hello',       1, true ),
( gen_random_uuid(), 'efff31af-621b-44b5-b1ad-131207e3a9ff', 'b2b60002-0001-0000-0000-000000000001',
  'b2b60002-0001-0000-0000-000000000003', 'keyword', 'start',       2, true ),
( gen_random_uuid(), 'efff31af-621b-44b5-b1ad-131207e3a9ff', 'b2b60002-0001-0000-0000-000000000001',
  'b2b60002-0001-0000-0000-000000000003', 'keyword', 'menu',        3, true ),
( gen_random_uuid(), 'efff31af-621b-44b5-b1ad-131207e3a9ff', 'b2b60002-0001-0000-0000-000000000001',
  'b2b60002-0001-0000-0000-000000000003', 'keyword', 'appointment', 4, true ),
( gen_random_uuid(), 'efff31af-621b-44b5-b1ad-131207e3a9ff', 'b2b60002-0001-0000-0000-000000000001',
  'b2b60002-0001-0000-0000-000000000003', 'keyword', 'hospital',    5, true );

END $$;
