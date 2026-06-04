-- NMS Hospital — Patient Services Flow v2
-- 5 visible steps, emojis in buttons (edge-evaluator now strips both sides)
-- Owners: 097882e5-de20-4bef-b318-6b4f29f7eda0 + efff31af-621b-44b5-b1ad-131207e3a9ff

DO $$
BEGIN

-- ════════════════════════════════════════════════════════════════════════════
-- OWNER 1  (097882e5-de20-4bef-b318-6b4f29f7eda0) — skip if owner deleted
-- ════════════════════════════════════════════════════════════════════════════

IF EXISTS (SELECT 1 FROM owners WHERE id = '097882e5-de20-4bef-b318-6b4f29f7eda0') THEN

DELETE FROM flow_sessions WHERE owner_id = '097882e5-de20-4bef-b318-6b4f29f7eda0';
DELETE FROM flows          WHERE owner_id = '097882e5-de20-4bef-b318-6b4f29f7eda0';

INSERT INTO flows (id, owner_id, name, status, entry_node_id, created_at, updated_at)
VALUES (
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'NMS Hospital - Patient Services',
  'published', NULL, now(), now()
);

INSERT INTO flow_nodes (id, flow_id, owner_id, node_type, label, config, position_x, position_y)
VALUES

-- Step 0: Start
( 'b2b60001-0001-0000-0000-000000000002',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'start', 'Start', '{}', 0, 0 ),

-- Step 1: Welcome
( 'b2b60001-0001-0000-0000-000000000003',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Welcome',
  ($j${
    "text": "🏥 Welcome to *NMS Hospital!*\n\nYour health is our highest priority ❤️\n\nHow can we assist you today?",
    "buttons": [
      {"id": "btn_appt", "title": "📅 Book Appointment"},
      {"id": "btn_svc",  "title": "🩺 Our Services"},
      {"id": "btn_emer", "title": "🚨 Emergency"}
    ]
  }$j$)::jsonb,
  200, 150 ),

-- Step 2a: Book Appointment
( 'b2b60001-0001-0000-0000-000000000004',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Book Appointment',
  ($j${
    "text": "📅 *Book an Appointment*\n\nWe offer consultations across all departments 🏥\n\n🕐 *OPD Hours:* Mon – Sat, 8 AM – 8 PM\n📞 *Call us:* +91-XXXXXXXXXX\n🌐 *Online:* nmshospital.com/book\n\nOr reply with your *name + preferred date* and our team will call you back within 2 hours ✅",
    "buttons": [
      {"id": "btn_call",  "title": "📞 Call Us Now"},
      {"id": "btn_svc",   "title": "🩺 Our Services"},
      {"id": "btn_menu",  "title": "🏠 Main Menu"}
    ]
  }$j$)::jsonb,
  600, 300 ),

-- Step 2b: Our Services
( 'b2b60001-0001-0000-0000-000000000005',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Our Services',
  ($j${
    "text": "🩺 *Our Specialities*\n\n🫀 Cardiology\n🧠 Neurology\n🦴 Orthopaedics\n👶 Paediatrics\n🤰 Gynaecology\n👁️ Ophthalmology\n🦷 Dental Care\n🧪 Pathology & Diagnostics\n🩻 Radiology & Imaging\n💊 General Medicine\n\n✅ All departments open Mon–Sat\n🚨 Emergency care available 24/7",
    "buttons": [
      {"id": "btn_appt", "title": "📅 Book Appointment"},
      {"id": "btn_emer", "title": "🚨 Emergency"},
      {"id": "btn_menu", "title": "🏠 Main Menu"}
    ]
  }$j$)::jsonb,
  200, 300 ),

-- Step 2c: Emergency
( 'b2b60001-0001-0000-0000-000000000006',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Emergency Contact',
  ($j${
    "text": "🚨 *Emergency? Call Immediately!*\n\n📞 Emergency Helpline: *+91-XXXXXXXXXX*\n🚑 Ambulance: *+91-XXXXXXXXXX*\n\n🏥 *NMS Hospital*\n📍 [Your Address Here]\n\n⚠️ For life-threatening emergencies — *call now, do not wait!*\n\nOur emergency team is available *24 hours, 7 days a week* ❤️"
  }$j$)::jsonb,
  -200, 300 ),

-- Step 3: Call Enquiry
( 'b2b60001-0001-0000-0000-000000000009',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'message', 'Call Enquiry',
  ($j${
    "text": "📞 *Connecting You to Our Team!*\n\nPlease call us directly at:\n\n☎️ *+91-XXXXXXXXXX*\n🕐 Available: Mon–Sat, 8 AM – 8 PM\n\nAlternatively, our reception team will call you back — just share your name and number with us! 😊",
    "buttons": [
      {"id": "btn_menu", "title": "🏠 Main Menu"}
    ]
  }$j$)::jsonb,
  800, 450 ),

-- Step 4: End
( 'b2b60001-0001-0000-0000-000000000007',
  'b2b60001-0001-0000-0000-000000000001',
  '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'end', 'End',
  ($j${
    "farewell_message": "🙏 *Thank you for choosing NMS Hospital!*\n\nWe look forward to serving you 💙\n\nStay healthy and take care! 🌟\n\nType *hi* anytime to reach us again."
  }$j$)::jsonb,
  200, 550 );

UPDATE flows SET entry_node_id = 'b2b60001-0001-0000-0000-000000000002'
  WHERE id = 'b2b60001-0001-0000-0000-000000000001';

INSERT INTO flow_edges
  (id, flow_id, owner_id, source_node_id, target_node_id,
   condition_type, condition_value, condition_variable, condition_expression,
   is_fallback, priority, label)
VALUES
-- start → welcome
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000002', 'b2b60001-0001-0000-0000-000000000003',
  'always', NULL, NULL, NULL, false, 0, NULL ),
-- welcome → book appointment
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000003', 'b2b60001-0001-0000-0000-000000000004',
  'equals', '📅 Book Appointment', NULL, NULL, false, 0, NULL ),
-- welcome → our services
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000003', 'b2b60001-0001-0000-0000-000000000005',
  'equals', '🩺 Our Services', NULL, NULL, false, 1, NULL ),
-- welcome → emergency
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000003', 'b2b60001-0001-0000-0000-000000000006',
  'equals', '🚨 Emergency', NULL, NULL, false, 2, NULL ),
-- book → call enquiry
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000004', 'b2b60001-0001-0000-0000-000000000009',
  'equals', '📞 Call Us Now', NULL, NULL, false, 0, NULL ),
-- book → our services
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000004', 'b2b60001-0001-0000-0000-000000000005',
  'equals', '🩺 Our Services', NULL, NULL, false, 1, NULL ),
-- book → main menu
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000004', 'b2b60001-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 2, NULL ),
-- services → book
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000005', 'b2b60001-0001-0000-0000-000000000004',
  'equals', '📅 Book Appointment', NULL, NULL, false, 0, NULL ),
-- services → emergency
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000005', 'b2b60001-0001-0000-0000-000000000006',
  'equals', '🚨 Emergency', NULL, NULL, false, 1, NULL ),
-- services → main menu
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000005', 'b2b60001-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 2, NULL ),
-- emergency → end
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000006', 'b2b60001-0001-0000-0000-000000000007',
  'always', NULL, NULL, NULL, false, 0, NULL ),
-- call enquiry → main menu
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000009', 'b2b60001-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 0, NULL ),
-- call enquiry → end (always fallback after showing info)
( gen_random_uuid(), 'b2b60001-0001-0000-0000-000000000001', '097882e5-de20-4bef-b318-6b4f29f7eda0',
  'b2b60001-0001-0000-0000-000000000009', 'b2b60001-0001-0000-0000-000000000007',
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
  'b2b60001-0001-0000-0000-000000000003', 'keyword', 'hospital',    5, true ),
( gen_random_uuid(), '097882e5-de20-4bef-b318-6b4f29f7eda0', 'b2b60001-0001-0000-0000-000000000001',
  'b2b60001-0001-0000-0000-000000000006', 'keyword', 'emergency',   6, true );

END IF; -- owner 1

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
  'published', NULL, now(), now()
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
  ($j${
    "text": "🏥 Welcome to *NMS Hospital!*\n\nYour health is our highest priority ❤️\n\nHow can we assist you today?",
    "buttons": [
      {"id": "btn_appt", "title": "📅 Book Appointment"},
      {"id": "btn_svc",  "title": "🩺 Our Services"},
      {"id": "btn_emer", "title": "🚨 Emergency"}
    ]
  }$j$)::jsonb,
  200, 150 ),

( 'b2b60002-0001-0000-0000-000000000004',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'message', 'Book Appointment',
  ($j${
    "text": "📅 *Book an Appointment*\n\nWe offer consultations across all departments 🏥\n\n🕐 *OPD Hours:* Mon – Sat, 8 AM – 8 PM\n📞 *Call us:* +91-XXXXXXXXXX\n🌐 *Online:* nmshospital.com/book\n\nOr reply with your *name + preferred date* and our team will call you back within 2 hours ✅",
    "buttons": [
      {"id": "btn_call",  "title": "📞 Call Us Now"},
      {"id": "btn_svc",   "title": "🩺 Our Services"},
      {"id": "btn_menu",  "title": "🏠 Main Menu"}
    ]
  }$j$)::jsonb,
  600, 300 ),

( 'b2b60002-0001-0000-0000-000000000005',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'message', 'Our Services',
  ($j${
    "text": "🩺 *Our Specialities*\n\n🫀 Cardiology\n🧠 Neurology\n🦴 Orthopaedics\n👶 Paediatrics\n🤰 Gynaecology\n👁️ Ophthalmology\n🦷 Dental Care\n🧪 Pathology & Diagnostics\n🩻 Radiology & Imaging\n💊 General Medicine\n\n✅ All departments open Mon–Sat\n🚨 Emergency care available 24/7",
    "buttons": [
      {"id": "btn_appt", "title": "📅 Book Appointment"},
      {"id": "btn_emer", "title": "🚨 Emergency"},
      {"id": "btn_menu", "title": "🏠 Main Menu"}
    ]
  }$j$)::jsonb,
  200, 300 ),

( 'b2b60002-0001-0000-0000-000000000006',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'message', 'Emergency Contact',
  ($j${
    "text": "🚨 *Emergency? Call Immediately!*\n\n📞 Emergency Helpline: *+91-XXXXXXXXXX*\n🚑 Ambulance: *+91-XXXXXXXXXX*\n\n🏥 *NMS Hospital*\n📍 [Your Address Here]\n\n⚠️ For life-threatening emergencies — *call now, do not wait!*\n\nOur emergency team is available *24 hours, 7 days a week* ❤️"
  }$j$)::jsonb,
  -200, 300 ),

( 'b2b60002-0001-0000-0000-000000000009',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'message', 'Call Enquiry',
  ($j${
    "text": "📞 *Connecting You to Our Team!*\n\nPlease call us directly at:\n\n☎️ *+91-XXXXXXXXXX*\n🕐 Available: Mon–Sat, 8 AM – 8 PM\n\nAlternatively, our reception team will call you back — just share your name and number with us! 😊",
    "buttons": [
      {"id": "btn_menu", "title": "🏠 Main Menu"}
    ]
  }$j$)::jsonb,
  800, 450 ),

( 'b2b60002-0001-0000-0000-000000000007',
  'b2b60002-0001-0000-0000-000000000001',
  'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'end', 'End',
  ($j${
    "farewell_message": "🙏 *Thank you for choosing NMS Hospital!*\n\nWe look forward to serving you 💙\n\nStay healthy and take care! 🌟\n\nType *hi* anytime to reach us again."
  }$j$)::jsonb,
  200, 550 );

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
  'equals', '🚨 Emergency', NULL, NULL, false, 2, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000004', 'b2b60002-0001-0000-0000-000000000009',
  'equals', '📞 Call Us Now', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000004', 'b2b60002-0001-0000-0000-000000000005',
  'equals', '🩺 Our Services', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000004', 'b2b60002-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 2, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000005', 'b2b60002-0001-0000-0000-000000000004',
  'equals', '📅 Book Appointment', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000005', 'b2b60002-0001-0000-0000-000000000006',
  'equals', '🚨 Emergency', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000005', 'b2b60002-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 2, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000006', 'b2b60002-0001-0000-0000-000000000007',
  'always', NULL, NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000009', 'b2b60002-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'b2b60002-0001-0000-0000-000000000001', 'efff31af-621b-44b5-b1ad-131207e3a9ff',
  'b2b60002-0001-0000-0000-000000000009', 'b2b60002-0001-0000-0000-000000000007',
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
  'b2b60002-0001-0000-0000-000000000003', 'keyword', 'hospital',    5, true ),
( gen_random_uuid(), 'efff31af-621b-44b5-b1ad-131207e3a9ff', 'b2b60002-0001-0000-0000-000000000001',
  'b2b60002-0001-0000-0000-000000000006', 'keyword', 'emergency',   6, true );

END $$;
