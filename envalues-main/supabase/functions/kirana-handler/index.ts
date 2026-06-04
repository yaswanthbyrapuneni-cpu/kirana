// supabase/functions/kirana-handler/index.ts
// Thin wrapper — used by kirana-timeout and for direct testing.
// Core logic lives in _shared/kirana.ts

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { checkTimedOutSessions } from '../_shared/kirana.ts'
import { getCorsHeaders } from '../_shared/whatsapp.ts'

const supabaseUrl = Deno.env.get('SUPABASE_URL')!
const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!

serve(async (req) => {
  const corsHeaders = getCorsHeaders()
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders })

  if (req.method === 'POST') {
    try {
      const supabase = createClient(supabaseUrl, supabaseServiceKey)
      const payload = await req.json().catch(() => ({}))

      if (payload?.action === 'check_timeouts') {
        await checkTimedOutSessions(supabase)
        return new Response(JSON.stringify({ ok: true, action: 'check_timeouts' }), {
          status: 200,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        })
      }

      return new Response(JSON.stringify({ ok: true, service: 'kirana-handler' }), {
        status: 200,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    } catch (err: any) {
      return new Response(JSON.stringify({ error: err?.message ?? String(err) }), {
        status: 500,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    }
  }

  return new Response(JSON.stringify({ ok: true, service: 'kirana-handler' }), {
    status: 200,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  })
})
