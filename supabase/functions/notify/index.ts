// Sends a new chat message or call to the phones of the people it's for.
// Called only by the database (docs/supabase/app-notifications.sql), which sends the message's id and a shared secret.
//
// Function secrets, all optional. A phone whose sender isn't set up is skipped:
//   NOTIFY_SECRET                                 the same text as notify_secret in the vault (required)
//   APNS_KEY, APNS_KEY_ID, APNS_TEAM_ID           Apple: the .p8 key's text, its id, and the team's id
//   APNS_TEST_KEY, APNS_TEST_KEY_ID               Apple: a Sandbox key, for builds run from Xcode. Only when the key above is Production only
//   FCM_SERVICE_ACCOUNT                           Google: the service account's JSON
import { createClient } from 'npm:@supabase/supabase-js@2.99.0'

type Target = {
  token: string; kind: 'alert' | 'call'; platform: 'ios' | 'android'; app: string; is_test: boolean
  how: 'ring' | 'tell'; room_id: string; sender: string; who: string; title: string | null; body: string
}

const env = (name: string) => Deno.env.get(name) ?? ''

function secretKey(): string {
  const keys = env('SUPABASE_SECRET_KEYS')
  return (keys ? JSON.parse(keys).default : undefined) ?? env('SUPABASE_SERVICE_ROLE_KEY')
}

const base64url = (data: Uint8Array | string) =>
  btoa(typeof data === 'string' ? data : String.fromCharCode(...data)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')

const pem = (text: string) =>
  Uint8Array.from(atob(text.replace(/\\n/g, '').replace(/-----[^-]+-----|\s/g, '')), (c) => c.charCodeAt(0))

async function sign(header: object, claims: object, key: string, algorithm: 'ES256' | 'RS256'): Promise<string> {
  const how = algorithm === 'ES256' ? { name: 'ECDSA', namedCurve: 'P-256', hash: 'SHA-256' } : { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }
  const imported = await crypto.subtle.importKey('pkcs8', pem(key), how, false, ['sign'])
  const text = `${base64url(JSON.stringify({ alg: algorithm, ...header }))}.${base64url(JSON.stringify(claims))}`
  return `${text}.${base64url(new Uint8Array(await crypto.subtle.sign(how, imported, new TextEncoder().encode(text))))}`
}

// Apple wants one pass used for a while, not a new one each time.
const passes = new Map<string, { text: string; made: number }>()
const appleKey = (test: boolean) => test && env('APNS_TEST_KEY') ? { key: env('APNS_TEST_KEY'), id: env('APNS_TEST_KEY_ID') } : { key: env('APNS_KEY'), id: env('APNS_KEY_ID') }
async function applePass(test: boolean): Promise<string> {
  const { key, id } = appleKey(test)
  let pass = passes.get(id)
  const now = Math.floor(Date.now() / 1000)
  if (!pass || now - pass.made > 40 * 60) {
    pass = { made: now, text: await sign({ kid: id }, { iss: env('APNS_TEAM_ID'), iat: now }, key, 'ES256') }
    passes.set(id, pass)
  }
  return pass.text
}

let google: { text: string; until: number } | undefined
async function googlePass(account: { client_email: string; private_key: string; token_uri: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000)
  if (!google || google.until < now + 60) {
    const assertion = await sign({ typ: 'JWT' }, {
      iss: account.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: account.token_uri, iat: now, exp: now + 3600,
    }, account.private_key, 'RS256')
    const reply = await fetch(account.token_uri, {
      method: 'POST', body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
    })
    if (!reply.ok) throw new Error(`Google sign-in ${reply.status}`)
    const { access_token, expires_in } = await reply.json()
    google = { text: access_token, until: now + expires_in }
  }
  return google.text
}

/** True when the phone is gone and should be forgotten. */
async function toApple(t: Target): Promise<boolean> {
  const ring = t.how === 'ring'
  const host = env('APNS_HOST') || (t.is_test ? 'https://api.sandbox.push.apple.com' : 'https://api.push.apple.com')
  const payload = ring
    ? { room: t.room_id, from: t.sender, name: t.who }
    : { aps: { alert: { title: t.title ? `${t.who} in ${t.title}` : t.who, body: t.body }, sound: 'default', 'thread-id': t.room_id }, room: t.room_id }
  const reply = await fetch(`${host}/3/device/${encodeURIComponent(t.token)}`, {
    method: 'POST',
    headers: {
      authorization: `bearer ${await applePass(t.is_test)}`,
      'apns-topic': ring ? `${t.app}.voip` : t.app,
      'apns-push-type': ring ? 'voip' : 'alert',
      'apns-priority': '10',
      // A ring that arrives late is worse than none. A message can wait a day.
      'apns-expiration': ring ? '0' : String(Math.floor(Date.now() / 1000) + 86400),
    },
    body: JSON.stringify(payload),
  })
  if (reply.ok) { await reply.body?.cancel(); return false }
  const { reason } = await reply.json().catch(() => ({ reason: '' }))
  if (reply.status === 410 || reason === 'BadDeviceToken' || reason === 'DeviceTokenNotForTopic') return true
  throw new Error(`Apple ${reply.status} ${reason}`)
}

async function toGoogle(t: Target): Promise<boolean> {
  const account = JSON.parse(env('FCM_SERVICE_ACCOUNT'))
  const ring = t.how === 'ring'
  // Data only, so the app decides how it looks and can ring like a phone.
  const reply = await fetch(`${env('FCM_HOST') || 'https://fcm.googleapis.com'}/v1/projects/${account.project_id}/messages:send`, {
    method: 'POST',
    headers: { authorization: `Bearer ${await googlePass(account)}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      message: {
        // Google's name for one installed app. It replaced registration tokens, which this field refuses.
        fid: t.token,
        // Google refuses a message with a field called "from".
        data: { how: t.how, room: t.room_id, sender: t.sender, name: t.who, title: t.title ?? '', body: t.body },
        android: { priority: 'HIGH', ttl: ring ? '0s' : '86400s' },
      },
    }),
  })
  if (reply.ok) { await reply.body?.cancel(); return false }
  const text = await reply.text()
  if (reply.status === 404 || text.includes('UNREGISTERED')) return true
  throw new Error(`Google ${reply.status}`)
}

async function same(a: string, b: string): Promise<boolean> {
  const hash = async (text: string) => new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)))
  const [x, y] = await Promise.all([hash(a), hash(b)])
  return x.reduce((different, byte, i) => different | (byte ^ y[i]), 0) === 0
}

Deno.serve(async (req) => {
  const secret = env('NOTIFY_SECRET')
  if (req.method !== 'POST' || !secret || !(await same(req.headers.get('x-notify-secret') ?? '', secret))) return new Response(null, { status: 404 })
  const { message } = await req.json().catch(() => ({}))
  if (typeof message !== 'string') return new Response(null, { status: 400 })

  const admin = createClient(env('SUPABASE_URL'), secretKey(), { auth: { persistSession: false, autoRefreshToken: false } })
  const { data, error } = await admin.rpc('notice_targets', { p_message: message })
  if (error) { console.error('notify: could not read targets', error.message); return new Response(null, { status: 502 }) }

  const isReady = (t: Target) => {
    if (t.platform === 'android') return !!env('FCM_SERVICE_ACCOUNT')
    const { key, id } = appleKey(t.is_test)
    return !!(key && id && env('APNS_TEAM_ID'))
  }
  const gone: string[] = []
  let sent = 0
  await Promise.all((data as Target[]).filter(isReady).map(async (t) => {
    try {
      if (await (t.platform === 'ios' ? toApple(t) : toGoogle(t))) gone.push(t.token)
      else sent += 1
    } catch (problem) {
      console.error('notify: not sent', problem instanceof Error ? problem.message : problem)
    }
  }))
  if (gone.length) await admin.from('devices').delete().in('token', gone)
  return Response.json({ sent, gone: gone.length })
})
