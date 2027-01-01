// Sign in with a username and password. Returns session tokens only.
// Sign-in with an email address goes straight to Supabase Auth and does not use this.
import { createClient } from 'npm:@supabase/supabase-js@2.99.0'

const ATTEMPTS = 10
const WINDOW_SECONDS = 15 * 60
const WRONG = 'Wrong username or password. You can also sign in with your email.'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

const reply = (status: number, body: unknown) =>
  Response.json(body, { status, headers: { ...cors, 'Cache-Control': 'no-store' } })

// Newer projects provide a dictionary of keys, older ones a single key.
function projectKey(dictionary: string, legacy: string): string {
  const keys = Deno.env.get(dictionary)
  const key = keys ? JSON.parse(keys).default : undefined
  return key ?? Deno.env.get(legacy) ?? ''
}

const options = { auth: { persistSession: false, autoRefreshToken: false } }

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return reply(405, { error: 'Use POST.' })

  const body = await req.json().catch(() => null)
  const username = typeof body?.username === 'string' ? body.username.trim().toLowerCase() : ''
  const password = typeof body?.password === 'string' ? body.password : ''
  if (!username || !password || username.length > 64 || password.length > 256) {
    return reply(400, { error: WRONG })
  }

  try {
    const url = Deno.env.get('SUPABASE_URL')!
    const admin = createClient(url, projectKey('SUPABASE_SECRET_KEYS', 'SUPABASE_SERVICE_ROLE_KEY'), options)

    const { data: profile, error: profileError } = await admin
      .from('profiles').select('id').eq('username', username).maybeSingle()
    if (profileError) throw profileError
    if (!profile) return reply(400, { error: WRONG })

    const { data: allowed, error: quotaError } = await admin.rpc('take_quota', {
      p_key: `sign-in:${profile.id}`, p_limit: ATTEMPTS, p_window_seconds: WINDOW_SECONDS,
    })
    if (quotaError) throw quotaError
    if (!allowed) {
      return reply(429, { error: 'Too many tries for this username. Wait 15 minutes, or sign in with your email.' })
    }

    const { data: account, error: accountError } = await admin.auth.admin.getUserById(profile.id)
    if (accountError) throw accountError
    if (!account.user?.email) return reply(400, { error: WRONG })

    const visitor = createClient(url, projectKey('SUPABASE_PUBLISHABLE_KEYS', 'SUPABASE_ANON_KEY'), options)
    const { data, error } = await visitor.auth.signInWithPassword({ email: account.user.email, password })
    if (error?.code === 'email_not_confirmed') {
      return reply(400, { error: 'Confirm your email first, then sign in.' })
    }
    if (error && (error.status ?? 500) >= 500) throw error
    if (error || !data.session) return reply(400, { error: WRONG })

    return reply(200, {
      access_token: data.session.access_token,
      refresh_token: data.session.refresh_token,
    })
  } catch (error) {
    console.error('sign-in failed', error instanceof Error ? error.message : error)
    return reply(500, { error: 'Sign in is not working right now. Try your email instead.' })
  }
})
