-- Sleep Studio Furniture — complete WhatsApp chatbot flow
-- Nodes: welcome → services branch + products branch (Alder + Duroflex)

DO $$
DECLARE
  v_owner_id uuid;
  v_flow_id  uuid := '5ee57100-0001-0000-0000-000000000000';
BEGIN

  SELECT id INTO v_owner_id FROM public.owners WHERE email = 'admin@sleepstudio.in' LIMIT 1;
  IF v_owner_id IS NULL THEN
    RAISE EXCEPTION 'Owner admin@sleepstudio.in not found';
  END IF;

  -- Idempotent: skip if triggers already seeded for this owner
  IF EXISTS (SELECT 1 FROM public.flow_triggers WHERE owner_id = v_owner_id AND trigger_value = 'hi' AND trigger_type = 'keyword') THEN
    RAISE NOTICE 'SleepStudio flow already seeded, skipping';
    RETURN;
  END IF;

  -- ── Clean up previous attempts ─────────────────────────────────────────────
  DELETE FROM public.flow_triggers WHERE flow_id = v_flow_id;
  DELETE FROM public.flow_edges    WHERE flow_id = v_flow_id;
  DELETE FROM public.flow_nodes    WHERE flow_id = v_flow_id;
  DELETE FROM public.flows         WHERE id      = v_flow_id;

  -- ── Flow record ────────────────────────────────────────────────────────────
  INSERT INTO public.flows (id, owner_id, name, status, entry_node_id, created_at, updated_at)
  VALUES (
    v_flow_id, v_owner_id,
    'Sleep Studio Main Flow', 'published',
    '5ee57100-0001-0000-0000-000000000001',
    now(), now()
  );

  -- ── Nodes ──────────────────────────────────────────────────────────────────

  -- 01  Welcome — 2 buttons
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000001', v_flow_id, v_owner_id,
    'message', 'Welcome',
    jsonb_build_object(
      'text', E'👋 Welcome to *Sleep Studio Furniture* – Chandrasekharpur! 🛋️\n\nWe are delighted to have you here. Whether you are looking for premium furniture or need assistance with your existing purchase, we have got you covered!\n\nHow can we help you today?',
      'buttons', jsonb_build_array(
        jsonb_build_object('id','products','title','🛒 Products'),
        jsonb_build_object('id','services','title','🛠️ Services')
      )
    ),
    now(), now()
  );

  -- 02  Ask service reason — message
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000002', v_flow_id, v_owner_id,
    'message', 'Ask Reason',
    jsonb_build_object(
      'text', E'🛠️ *Services Request*\n\nThank you for reaching out! We are here to help. 😊\n\nCould you please *describe the reason* for your service request?\n_(e.g. repair, assembly, damage, etc.)_'
    ),
    now(), now()
  );

  -- 03  Capture service reason — input
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000003', v_flow_id, v_owner_id,
    'input', 'Capture Reason',
    jsonb_build_object('store_as','service_reason'),
    now(), now()
  );

  -- 04  Ask for photo — message
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000004', v_flow_id, v_owner_id,
    'message', 'Ask Photo',
    jsonb_build_object(
      'text', E'📸 Got it! Thank you for letting us know.\n\nCould you please *share a photo* of the item that needs servicing? This helps our team prepare in advance and serve you better. 🙏'
    ),
    now(), now()
  );

  -- 05  Capture photo — input (rawText = "[photo]" or caption when user sends image)
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000005', v_flow_id, v_owner_id,
    'input', 'Capture Photo',
    jsonb_build_object('store_as','customer_photo'),
    now(), now()
  );

  -- 06  Acknowledge photo + ask address — message
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000006', v_flow_id, v_owner_id,
    'message', 'Ack Photo',
    jsonb_build_object(
      'text', E'✅ *Thanks for sharing!* We have received your photo.\n\nNow, could you please share your *complete address* (including area and city) so our service team can visit you?'
    ),
    now(), now()
  );

  -- 07  Capture address — input
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000007', v_flow_id, v_owner_id,
    'input', 'Capture Address',
    jsonb_build_object('store_as','customer_address'),
    now(), now()
  );

  -- 08  Services thank-you — message
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000008', v_flow_id, v_owner_id,
    'message', 'Services End',
    jsonb_build_object(
      'text', E'🙏 *Thank you!*\n\nYour service request has been successfully registered. Our *services team will contact you shortly* to schedule a visit at your convenience.\n\nWe appreciate your trust in Sleep Studio! 😊'
    ),
    now(), now()
  );

  -- 09  Products menu — 2 buttons
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000009', v_flow_id, v_owner_id,
    'message', 'Products Menu',
    jsonb_build_object(
      'text', E'🛒 *Explore Our Collections*\n\nChoose a category to browse our premium range:',
      'buttons', jsonb_build_array(
        jsonb_build_object('id','alder','title','🪑 Alder Furnitures'),
        jsonb_build_object('id','duroflex','title','🛏️ Duroflex Mattress')
      )
    ),
    now(), now()
  );

  -- 10  Alder Furnitures list (15 items → 2 sections of 10+5)
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000010', v_flow_id, v_owner_id,
    'message', 'Alder Menu',
    jsonb_build_object(
      'text', E'🪑 *Alder Furnitures*\n\nBrowse our premium furniture collections:\n_(Tap the button below to choose)_',
      'list_button_text', 'Browse Products',
      'buttons', jsonb_build_array(
        jsonb_build_object('id','beds',          'title','Beds'),
        jsonb_build_object('id','bed_side_table','title','Bed Side Table'),
        jsonb_build_object('id','wardrobes',     'title','Wardrobes'),
        jsonb_build_object('id','dressers',      'title','Dressers'),
        jsonb_build_object('id','dining_sets',   'title','Dining Sets'),
        jsonb_build_object('id','dining_chairs', 'title','Dining Chairs'),
        jsonb_build_object('id','sofa_sets',     'title','Sofa Sets'),
        jsonb_build_object('id','centre_tables', 'title','Centre Tables'),
        jsonb_build_object('id','lobby_chairs',  'title','Lobby & Bedroom Chairs'),
        jsonb_build_object('id','storage',       'title','Storage & MultiUtility'),
        jsonb_build_object('id','tv_units',      'title','TV & LCD Units'),
        jsonb_build_object('id','display_units', 'title','Display Units'),
        jsonb_build_object('id','office_tables', 'title','Office & Study Tables'),
        jsonb_build_object('id','office_chair',  'title','Office Chair'),
        jsonb_build_object('id','metallico',     'title','Metallico Collection')
      )
    ),
    now(), now()
  );

  -- 11  Duroflex Mattress list (5 items)
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000011', v_flow_id, v_owner_id,
    'message', 'Duroflex Menu',
    jsonb_build_object(
      'text', E'🛏️ *Duroflex Mattress*\n\nChoose from our premium mattress range:\n_(Tap the button below to choose)_',
      'list_button_text', 'Browse Mattresses',
      'buttons', jsonb_build_array(
        jsonb_build_object('id','orthopedic',    'title','Orthopedic'),
        jsonb_build_object('id','energise',      'title','Energise'),
        jsonb_build_object('id','natural_living','title','Natural Living'),
        jsonb_build_object('id','essential',     'title','Essential'),
        jsonb_build_object('id','livein',        'title','Livein Series')
      )
    ),
    now(), now()
  );

  -- 12  Agent contact — message
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000012', v_flow_id, v_owner_id,
    'message', 'Agent Contact',
    jsonb_build_object(
      'text', E'✅ Great choice!\n\nOur *sales agent will contact you shortly* to provide more details, pricing, and availability.\n\nThank you for your interest in Sleep Studio! 😊'
    ),
    now(), now()
  );

  -- 13  End
  INSERT INTO public.flow_nodes (id, flow_id, owner_id, node_type, label, config, created_at, updated_at)
  VALUES (
    '5ee57100-0001-0000-0000-000000000013', v_flow_id, v_owner_id,
    'end', 'End',
    jsonb_build_object('farewell_message',''),
    now(), now()
  );

  -- ── Edges ──────────────────────────────────────────────────────────────────

  -- welcome → services
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000001',
    '5ee57100-0001-0000-0000-000000000002',
    'equals', 'services', 1, false, now());

  -- welcome → products
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000001',
    '5ee57100-0001-0000-0000-000000000009',
    'equals', 'products', 2, false, now());

  -- welcome → welcome (fallback loop)
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000001',
    '5ee57100-0001-0000-0000-000000000001',
    'always', '', 99, true, now());

  -- ask_reason → capture_reason
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000002',
    '5ee57100-0001-0000-0000-000000000003',
    'always', '', 1, true, now());

  -- capture_reason → ask_picture
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000003',
    '5ee57100-0001-0000-0000-000000000004',
    'always', '', 1, true, now());

  -- ask_picture → capture_picture
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000004',
    '5ee57100-0001-0000-0000-000000000005',
    'always', '', 1, true, now());

  -- capture_picture → ack_photo
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000005',
    '5ee57100-0001-0000-0000-000000000006',
    'always', '', 1, true, now());

  -- ack_photo → capture_address
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000006',
    '5ee57100-0001-0000-0000-000000000007',
    'always', '', 1, true, now());

  -- capture_address → services_end
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000007',
    '5ee57100-0001-0000-0000-000000000008',
    'always', '', 1, true, now());

  -- services_end → end
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000008',
    '5ee57100-0001-0000-0000-000000000013',
    'always', '', 1, true, now());

  -- products_menu → alder
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000009',
    '5ee57100-0001-0000-0000-000000000010',
    'equals', 'alder', 1, false, now());

  -- products_menu → duroflex
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000009',
    '5ee57100-0001-0000-0000-000000000011',
    'equals', 'duroflex', 2, false, now());

  -- products_menu → products_menu (fallback loop)
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000009',
    '5ee57100-0001-0000-0000-000000000009',
    'always', '', 99, true, now());

  -- alder_menu → agent_contact (any selection → fallback)
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000010',
    '5ee57100-0001-0000-0000-000000000012',
    'always', '', 99, true, now());

  -- duroflex_menu → agent_contact (any selection → fallback)
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000011',
    '5ee57100-0001-0000-0000-000000000012',
    'always', '', 99, true, now());

  -- agent_contact → end
  INSERT INTO public.flow_edges (id, flow_id, owner_id, source_node_id, target_node_id, condition_type, condition_value, priority, is_fallback, created_at)
  VALUES (gen_random_uuid(), v_flow_id, v_owner_id,
    '5ee57100-0001-0000-0000-000000000012',
    '5ee57100-0001-0000-0000-000000000013',
    'always', '', 1, true, now());

  -- ── Triggers ───────────────────────────────────────────────────────────────

  INSERT INTO public.flow_triggers (id, flow_id, owner_id, trigger_type, trigger_value, priority, is_active, created_at)
  VALUES
    (gen_random_uuid(), v_flow_id, v_owner_id, 'keyword', 'hi',    1, true, now()),
    (gen_random_uuid(), v_flow_id, v_owner_id, 'keyword', 'hello', 2, true, now()),
    (gen_random_uuid(), v_flow_id, v_owner_id, 'keyword', 'menu',  3, true, now()),
    (gen_random_uuid(), v_flow_id, v_owner_id, 'default', '',      99, true, now());

  RAISE NOTICE 'Sleep Studio flow created. owner_id=%, flow_id=%', v_owner_id, v_flow_id;

END $$;
