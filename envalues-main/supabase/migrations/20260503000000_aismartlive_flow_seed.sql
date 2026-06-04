-- AISmartLive Solutions — WhatsApp Product Showcase Flow (seed data)
-- Owner: 08518024-9594-4f63-9fef-ba9039146cb7 (krishnasai1397@gmail.com)

DO $$
BEGIN

-- ── 1. Clean existing flows (sessions first due to RESTRICT FK) ───────────────
DELETE FROM flow_sessions
  WHERE owner_id = '08518024-9594-4f63-9fef-ba9039146cb7';

DELETE FROM flows
  WHERE owner_id = '08518024-9594-4f63-9fef-ba9039146cb7';
-- Cascades: flow_nodes, flow_edges, flow_triggers

-- ── 2. Flow row ───────────────────────────────────────────────────────────────
INSERT INTO flows (id, owner_id, name, status, entry_node_id, created_at, updated_at)
VALUES (
  'a1a50001-0001-0000-0000-000000000001',
  '08518024-9594-4f63-9fef-ba9039146cb7',
  'AISmartLive - Product Showcase',
  'published',
  NULL,   -- patched after nodes insert
  now(), now()
);

-- ── 3. Nodes ──────────────────────────────────────────────────────────────────
INSERT INTO flow_nodes (id, flow_id, owner_id, node_type, label, config, position_x, position_y)
VALUES

( 'a1a50001-0001-0000-0000-000000000002',
  'a1a50001-0001-0000-0000-000000000001',
  '08518024-9594-4f63-9fef-ba9039146cb7',
  'start', 'Start', '{}', 0, 0 ),

( 'a1a50001-0001-0000-0000-000000000003',
  'a1a50001-0001-0000-0000-000000000001',
  '08518024-9594-4f63-9fef-ba9039146cb7',
  'message', 'Welcome',
  ($j${"text":"🤖 Welcome to *AISmartLive Solutions!*\n\nWe empower businesses with Next-Gen AI Solutions 🚀\n\nWhich of our AI products interests you?","buttons":[{"id":"btn_sense","title":"🔍 Sense Minds 360"},{"id":"btn_alankara","title":"💍 Alankara AI"},{"id":"btn_astra","title":"📚 AstraVidya AI"}]}$j$)::jsonb,
  200, 150 ),

( 'a1a50001-0001-0000-0000-000000000004',
  'a1a50001-0001-0000-0000-000000000001',
  '08518024-9594-4f63-9fef-ba9039146cb7',
  'message', 'Sense Minds 360',
  ($j${"text":"🔍 *Sense Minds 360*\n\nIntelligent Sensing technology that transforms how you monitor and respond to your environment.\n\n📊 Real-time data analysis\n🎯 Smart anomaly detection\n⚡ Instant actionable insights\n\nPerfect for businesses that need intelligent monitoring at scale!","buttons":[{"id":"btn_schedule","title":"📞 Schedule a Call"},{"id":"btn_menu","title":"🏠 Main Menu"}]}$j$)::jsonb,
  650, 300 ),

( 'a1a50001-0001-0000-0000-000000000005',
  'a1a50001-0001-0000-0000-000000000001',
  '08518024-9594-4f63-9fef-ba9039146cb7',
  'message', 'Alankara AI',
  ($j${"text":"💍 *Alankara AI*\n\nVirtual Try-On for jewellery — let your customers see how pieces look on them before buying!\n\n✨ Try any jewellery virtually\n📸 Realistic AR experience\n🛍️ Boost conversions & reduce returns\n\nTransform your jewellery shopping experience today!","buttons":[{"id":"btn_schedule","title":"📞 Schedule a Call"},{"id":"btn_menu","title":"🏠 Main Menu"}]}$j$)::jsonb,
  200, 300 ),

( 'a1a50001-0001-0000-0000-000000000006',
  'a1a50001-0001-0000-0000-000000000001',
  '08518024-9594-4f63-9fef-ba9039146cb7',
  'message', 'AstraVidya AI',
  ($j${"text":"📚 *AstraVidya AI*\n\nInteractive Learning platform powered by AI — making education engaging, personalized, and effective.\n\n🎓 Personalized learning paths\n💡 AI-powered tutoring\n📈 Track learning progress\n\nReimagine education for the AI era!","buttons":[{"id":"btn_schedule","title":"📞 Schedule a Call"},{"id":"btn_menu","title":"🏠 Main Menu"}]}$j$)::jsonb,
  -250, 300 ),

( 'a1a50001-0001-0000-0000-000000000007',
  'a1a50001-0001-0000-0000-000000000001',
  '08518024-9594-4f63-9fef-ba9039146cb7',
  'message', 'Schedule a Call',
  ($j${"text":"📞 *Let us Connect!*\n\nOur team would love to show you what AI can do for your business 🚀\n\nReach out at:\n🌐 aismartlive.com\n📧 info@aismartlive.com\n\nWe will get back to you within 24 hours! 🙌"}$j$)::jsonb,
  200, 500 ),

( 'a1a50001-0001-0000-0000-000000000008',
  'a1a50001-0001-0000-0000-000000000001',
  '08518024-9594-4f63-9fef-ba9039146cb7',
  'end', 'End',
  ($j${"farewell_message":"🙏 Thank you for your interest in AISmartLive!\n\nWe are excited to help transform your business with AI. Talk soon! 👋"}$j$)::jsonb,
  200, 650 );

-- Patch circular FK
UPDATE flows
  SET entry_node_id = 'a1a50001-0001-0000-0000-000000000002'
  WHERE id = 'a1a50001-0001-0000-0000-000000000001';

-- ── 4. Edges ──────────────────────────────────────────────────────────────────
INSERT INTO flow_edges
  (id, flow_id, owner_id, source_node_id, target_node_id,
   condition_type, condition_value, condition_variable, condition_expression,
   is_fallback, priority, label)
VALUES
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000002', 'a1a50001-0001-0000-0000-000000000003',
  'always', NULL, NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000003', 'a1a50001-0001-0000-0000-000000000004',
  'equals', '🔍 Sense Minds 360', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000003', 'a1a50001-0001-0000-0000-000000000005',
  'equals', '💍 Alankara AI', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000003', 'a1a50001-0001-0000-0000-000000000006',
  'equals', '📚 AstraVidya AI', NULL, NULL, false, 2, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000004', 'a1a50001-0001-0000-0000-000000000007',
  'equals', '📞 Schedule a Call', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000004', 'a1a50001-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000005', 'a1a50001-0001-0000-0000-000000000007',
  'equals', '📞 Schedule a Call', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000005', 'a1a50001-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000006', 'a1a50001-0001-0000-0000-000000000007',
  'equals', '📞 Schedule a Call', NULL, NULL, false, 0, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000006', 'a1a50001-0001-0000-0000-000000000003',
  'equals', '🏠 Main Menu', NULL, NULL, false, 1, NULL ),
( gen_random_uuid(), 'a1a50001-0001-0000-0000-000000000001', '08518024-9594-4f63-9fef-ba9039146cb7',
  'a1a50001-0001-0000-0000-000000000007', 'a1a50001-0001-0000-0000-000000000008',
  'always', NULL, NULL, NULL, false, 0, NULL );

-- ── 5. Triggers ───────────────────────────────────────────────────────────────
INSERT INTO flow_triggers
  (id, owner_id, flow_id, target_node_id, trigger_type, trigger_value, priority, is_active)
VALUES
( gen_random_uuid(), '08518024-9594-4f63-9fef-ba9039146cb7', 'a1a50001-0001-0000-0000-000000000001',
  'a1a50001-0001-0000-0000-000000000003', 'keyword', 'hi',    0, true ),
( gen_random_uuid(), '08518024-9594-4f63-9fef-ba9039146cb7', 'a1a50001-0001-0000-0000-000000000001',
  'a1a50001-0001-0000-0000-000000000003', 'keyword', 'hello', 1, true ),
( gen_random_uuid(), '08518024-9594-4f63-9fef-ba9039146cb7', 'a1a50001-0001-0000-0000-000000000001',
  'a1a50001-0001-0000-0000-000000000003', 'keyword', 'start', 2, true ),
( gen_random_uuid(), '08518024-9594-4f63-9fef-ba9039146cb7', 'a1a50001-0001-0000-0000-000000000001',
  'a1a50001-0001-0000-0000-000000000003', 'keyword', 'menu',  3, true );
-- NOTE: no 'default' trigger — isSimpleCompatible() only allows 'keyword' triggers

END $$;
