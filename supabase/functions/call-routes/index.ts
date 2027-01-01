// Ways for a call to get through, for signed-in people. Adds Cloudflare's relay when it's set up,
// for the networks where two phones can't reach each other directly.
//
// Function secrets: TURN_KEY_ID and TURN_KEY_API_TOKEN. Without them, calls still work on most networks.
import { createClient } from 'npm:@supabase/supabase-js@2.99.0'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
const reply = (status: number, body: unknown) => Response.json(body, { status, headers: { ...cors, 'Cache-Control': 'no-store' } })
const free = [{ urls: ['stun:stun.cloudflare.com:3478', 'stun:stun.l.google.com:19302'] }]

// Newer projects provide a dictionary of keys, older ones a single key.
function projectKey(dictionary: string, legacy: string): string {
  const keys = Deno.env.get(dictionary)
  return (keys ? JSON.parse(keys).default : undefined) ?? Deno.env.get(legacy) ?? ''
}

const options = { auth: { persistSession: false, autoRefreshToken: false } }
const PER_PERSON_PER_DAY = 30, ALL_TOGETHER_PER_DAY = 500
// Long enough for a morning of trading together.
const GOOD_FOR = 3 * 60 * 60

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return reply(405, { error: 'Use POST.' })
  const url = Deno.env.get('SUPABASE_URL')!
  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '')
  const { data: { user } } = token
    ? await createClient(url, projectKey('SUPABASE_PUBLISHABLE_KEYS', 'SUPABASE_ANON_KEY'), options).auth.getUser(token)
    : { data: { user: null } }
  if (!user) return reply(401, { error: 'Sign in to call.' })

  const id = Deno.env.get('TURN_KEY_ID'), key = Deno.env.get('TURN_KEY_API_TOKEN')
  if (!id || !key) return reply(200, { iceServers: free })
  try {
    // The relay is paid for by how much goes through it, so passes to it are counted.
    const admin = createClient(url, projectKey('SUPABASE_SECRET_KEYS', 'SUPABASE_SERVICE_ROLE_KEY'), options)
    for (const [who, limit] of [[user.id, PER_PERSON_PER_DAY], ['all', ALL_TOGETHER_PER_DAY]]) {
      const { data: allowed, error } = await admin.rpc('take_quota', { p_key: `call-routes:${who}`, p_limit: limit, p_window_seconds: 86400 })
      if (error) throw error
      if (!allowed) return reply(200, { iceServers: free })
    }
    const answer = await fetch(`${Deno.env.get('TURN_HOST') || 'https://rtc.live.cloudflare.com'}/v1/turn/keys/${id}/credentials/generate-ice-servers`, {
      method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' }, body: JSON.stringify({ ttl: GOOD_FOR }),
    })
    if (!answer.ok) throw new Error(`relay ${answer.status}`)
    const { iceServers } = await answer.json()
    return reply(200, { iceServers: iceServers.map((s: { urls: string | string[] }) => ({ ...s, urls: [s.urls].flat() })) })
  } catch (problem) {
    console.error('call-routes', problem instanceof Error ? problem.message : problem)
    return reply(200, { iceServers: free })
  }
})
