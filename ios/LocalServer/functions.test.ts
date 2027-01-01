// Run by functions.sh. Everything here is on this machine; the keys are made on the spot and open nothing.
import { assert, assertEquals } from 'jsr:@std/assert@1'
import postgres from 'npm:postgres@3'

const api = 'http://localhost:54321'
const b64 = (d: ArrayBuffer) => btoa(String.fromCharCode(...new Uint8Array(d)))
const key = new TextEncoder().encode('local-only-secret-that-is-long-enough-32')
async function jwt(role: string) {
  const u = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_')
  const text = `${u({ alg: 'HS256', typ: 'JWT' })}.${u({ role, exp: 4102444800 })}`
  const k = await crypto.subtle.importKey('raw', key, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'])
  return `${text}.${b64(await crypto.subtle.sign('HMAC', k, new TextEncoder().encode(text))).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_')}`
}

const hex = (t: string) => [...new TextEncoder().encode(t)].map((x) => x.toString(16)).join('')
// As long as the real ones can be: Google's are 22 characters.
const address = (t: string, platform = 'ios') => platform === 'ios' ? hex(t).padEnd(40, '0') : t.padEnd(22, '0')
const unhex = (path: string) => path.replace(/[0-9a-f]{40}$/, (t) => new TextDecoder().decode(Uint8Array.from(t.match(/../g)!, (x) => parseInt(x, 16))))

type Seen = { path: string; headers: Record<string, string>; body: any }
const apple: Seen[] = [], google: Seen[] = []
const quiet = { onListen() {} }

const ec = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify'])
const rsa = await crypto.subtle.generateKey({ name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' }, true, ['sign', 'verify'])
const pem = async (k: CryptoKey) => `-----BEGIN PRIVATE KEY-----\n${b64(await crypto.subtle.exportKey('pkcs8', k))}\n-----END PRIVATE KEY-----`
const bytes = (t: string) => Uint8Array.from(atob(t.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0))
async function signed(token: string, k: CryptoKey, how: any) {
  const [h, c, s] = token.split('.')
  return await crypto.subtle.verify(how, k, bytes(s), new TextEncoder().encode(`${h}.${c}`)) ? JSON.parse(new TextDecoder().decode(bytes(c))) : null
}

const servers = [
  Deno.serve({ port: 9101, ...quiet }, async (r) => {
    const path = unhex(new URL(r.url).pathname)
    apple.push({ path, headers: Object.fromEntries(r.headers), body: await r.json() })
    return path.includes('dead') ? Response.json({ reason: 'Unregistered' }, { status: 410 }) : new Response(null, { status: 200 })
  }),
  Deno.serve({ port: 9102, ...quiet }, async (r) => {
    if (new URL(r.url).pathname === '/token') {
      const claims = await signed(new URLSearchParams(await r.text()).get('assertion')!, rsa.publicKey, 'RSASSA-PKCS1-v1_5')
      return claims?.iss === 'pit@example.com' ? Response.json({ access_token: 'goog', expires_in: 3600 }) : new Response(null, { status: 401 })
    }
    google.push({ path: new URL(r.url).pathname, headers: Object.fromEntries(r.headers), body: await r.json() })
    return Response.json({})
  }),
  Deno.serve({ port: 9103, ...quiet }, async (r) => {
    assertEquals(r.headers.get('authorization'), 'Bearer relay-key')
    return Response.json({ iceServers: [{ urls: 'turn:relay.example:3478', username: 'u', credential: 'c' }] }, { status: 201 })
  }),
]

const anon = await jwt('anon')
function start(name: string, port: number, env: Record<string, string>) {
  // Deno.serve inside the function has no port option, so the port comes from the environment.
  return new Deno.Command(Deno.execPath(), {
    args: ['run', '--allow-all', '--no-lock', '--no-check', '--node-modules-dir=none', `supabase/functions/${name}/index.ts`], stdout: 'null', stderr: 'inherit',
    env: { DENO_SERVE_ADDRESS: `tcp:0.0.0.0:${port}`, SUPABASE_URL: api, SUPABASE_ANON_KEY: anon, ...env },
  }).spawn()
}

async function call(path: string, body: unknown, token?: string) {
  const r = await fetch(`${api}/${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: JSON.stringify(body) })
  const text = await r.text()
  return { status: r.status, body: text ? JSON.parse(text) : null }
}
async function trader() {
  const name = crypto.randomUUID()
  const { body } = await call('auth/v1/signup', { email: `${name}@example.com`, password: 'correct horse' })
  return { id: body.user.id as string, token: body.access_token as string, name }
}
const until = async (done: () => boolean) => { for (let i = 0; i < 80 && !done(); i++) await new Promise((r) => setTimeout(r, 100)); return done() }
const rest = () => new Promise((r) => setTimeout(r, 1500))

Deno.test({ name: 'messages and calls reach phones', sanitizeOps: false, sanitizeResources: false, async fn(t) {
  const notify = start('notify', 9201, {
    SUPABASE_SERVICE_ROLE_KEY: await jwt('service_role'), NOTIFY_SECRET: 'between us', APNS_KEY: await pem(ec.privateKey), APNS_KEY_ID: 'KEY1', APNS_TEST_KEY: await pem(ec.privateKey), APNS_TEST_KEY_ID: 'KEY2', APNS_TEAM_ID: 'TEAM1',
    APNS_HOST: 'http://localhost:9101', FCM_HOST: 'http://localhost:9102',
    FCM_SERVICE_ACCOUNT: JSON.stringify({ project_id: 'pit', client_email: 'pit@example.com', private_key: await pem(rsa.privateKey), token_uri: 'http://localhost:9102/token' }),
  })
  const routes = start('call-routes', 9202, { SUPABASE_SERVICE_ROLE_KEY: await jwt('service_role'), TURN_KEY_ID: 'k', TURN_KEY_API_TOKEN: 'relay-key', TURN_HOST: 'http://localhost:9103' })
  const plain = start('call-routes', 9203, {})
  for (const port of [9201, 9202, 9203]) for (let i = 0; i < 300; i++) { try { await (await fetch(`http://localhost:${port}`)).body?.cancel(); break } catch { await new Promise((r) => setTimeout(r, 100)) } }

  const sql = postgres({ host: Deno.env.get('DB_HOST') ?? '127.0.0.1', port: 54323, user: 'postgres', password: 'local', database: 'postgres' })
  try {
    await sql`delete from vault.secrets where name in ('notify_url', 'notify_secret')`
    await sql`select vault.create_secret('http://host.docker.internal:9201', 'notify_url')`
    await sql`select vault.create_secret('between us', 'notify_secret')`

    const a = await trader(), b = await trader(), room = crypto.randomUUID()
    for (const [x, y] of [[a, b], [b, a]]) await call('rest/v1/follows', { follower_id: x.id, following_id: y.id }, x.token)
    await call('rest/v1/live_rooms', { id: room, host_id: a.id, dm_peer_id: b.id, title: 'DM', room_type: 'dm', is_public: false }, a.token)
    const say = (who: typeof a, body: string, where = room) => call('rest/v1/live_room_messages', { room_id: where, user_id: who.id, body }, who.token)
    // Apple's addresses are hex, so the names are written that way: the pretend server reads them back.
    const phone = (who: typeof a, token: string, kind: string, platform = 'ios') => call('rest/v1/rpc/register_device', { p_token: address(token, platform), p_kind: kind, p_platform: platform, p_app: 'com.example.pit', p_test: true }, who.token)
    for (const [token, kind, platform] of [['alert', 'alert', 'ios'], ['ring', 'call', 'ios'], ['dead', 'alert', 'ios'], ['google', 'alert', 'android']]) assertEquals((await phone(b, token, kind, platform)).status, 204)
    await phone(a, 'mine', 'alert')
    const clear = () => { apple.length = 0; google.length = 0 }

    await t.step('a message', async () => {
      await say(a, 'took the sweep')
      assert(await until(() => apple.length === 2 && google.length === 1))
      const got = apple.find((x) => x.path.includes('/alert'))!
      assertEquals(got.body.aps.alert, { title: (await sql`select username from public.profiles where id = ${a.id}`)[0].username, body: 'took the sweep' })
      assertEquals([got.headers['apns-topic'], got.headers['apns-push-type']], ['com.example.pit', 'alert'])
      const claims = await signed(got.headers.authorization.slice(7), ec.publicKey, { name: 'ECDSA', hash: 'SHA-256' })
      assertEquals(claims.iss, 'TEAM1')
      assertEquals(google[0].body.message.data.how, 'tell')
      assertEquals(google[0].headers.authorization, 'Bearer goog')
      await rest()
      assertEquals((await sql`select count(*)::int n from public.devices where token = ${address('dead')}`)[0].n, 0)
    })
    await t.step('builds from Xcode and from Apple each get their own key', async () => {
      const kid = (x: Seen) => JSON.parse(atob(x.headers.authorization.slice(7).split('.')[0])).kid
      assertEquals(kid(apple.find((x) => x.path.includes('/alert'))!), 'KEY2')
      await call('rest/v1/rpc/register_device', { p_token: address('store'), p_kind: 'alert', p_platform: 'ios', p_app: 'com.example.pit', p_test: false }, b.token)
      clear()
      await say(a, 'one for each')
      assert(await until(() => apple.length === 2))
      assertEquals(kid(apple.find((x) => x.path.includes('/store'))!), 'KEY1')
      await call('rest/v1/rpc/forget_device', { p_token: address('store') }, b.token)
      await until(() => google.length === 1)
    })
    await t.step('notes from a call', async () => {
      clear()
      await say(a, '📋 CALL NOTES\n──\nprivate-ish')
      assert(await until(() => apple.length === 1))
      assertEquals(apple[0].body.aps.alert.body, 'sent notes from a call')
      await until(() => google.length === 1)
    })
    await t.step('a call, and only one ring for two quick tries', async () => {
      clear()
      await say(a, '📞 @liar started a call. Tap to join.'); await say(a, '📞 again')
      for (const ago of [25, 50, 75]) await sql`insert into public.live_room_messages (room_id, user_id, body, created_at) values (${room}, ${a.id}, '📞 once more', now() - make_interval(secs => ${ago}))`
      assert(await until(() => apple.length === 1 && google.length === 1)); await rest()
      assertEquals([apple.length, google.length], [1, 1])
      assertEquals([apple[0].headers['apns-topic'], apple[0].headers['apns-push-type'], apple[0].headers['apns-expiration']], ['com.example.pit.voip', 'voip', '0'])
      assertEquals(apple[0].body.room, room)
      // An Android phone has one address, so the same one that gets messages has to ring.
      const { fid, data } = google[0].body.message
      assertEquals([fid, data.how, data.room, data.sender], [address('google', 'android'), 'ring', room, a.id])
      assert(!('from' in data), 'Google refuses a message with this field')
      assert(apple[0].body.name !== '@liar')
    })
    await t.step('choices are kept to', async () => {
      clear()
      await call('rest/v1/rpc/set_alerts', { p_calls: false, p_messages: false, p_groups: false }, b.token)
      await say(a, 'hello?'); await rest()
      assertEquals(apple.length + google.length, 0)
      await call('rest/v1/rpc/set_alerts', { p_calls: true, p_messages: true, p_groups: false }, b.token)
      const group = crypto.randomUUID()
      await call('rest/v1/live_rooms', { id: group, host_id: a.id, title: 'Night desk', room_type: 'group', is_public: false }, a.token)
      await call('rest/v1/live_room_members', [a, b].map((x) => ({ room_id: group, user_id: x.id })), a.token)
      await say(a, 'morning all', group); await rest()
      assertEquals(apple.length + google.length, 0)
      await call('rest/v1/rpc/set_alerts', { p_calls: true, p_messages: true, p_groups: true }, b.token)
      await say(a, 'anyone?', group)
      assert(await until(() => apple.length === 1))
      assert(apple[0].body.aps.alert.title.endsWith(' in Night desk'))
    })
    await t.step('a phone follows whoever signed in last', async () => {
      clear()
      const c = await trader()
      await phone(c, 'alert', 'alert'); await phone(c, 'google', 'alert', 'android')
      await say(a, 'for b only'); await rest()
      assertEquals(apple.length + google.length, 0)
      await phone(b, 'alert', 'alert')
    })
    await t.step('a block stops all of it', async () => {
      clear()
      await sql`insert into public.blocks (blocker_id, blocked_id) values (${b.id}, ${a.id})`
      await say(a, 'one more'); await rest()
      await sql`alter table public.live_room_messages disable trigger user`
      const [{ id }] = await sql`insert into public.live_room_messages (room_id, user_id, body) values (${room}, ${a.id}, 'past the rules') returning id`
      await sql`alter table public.live_room_messages enable trigger user`
      assertEquals((await sql`select * from public.notice_targets(${id})`).length, 0)
      assertEquals(apple.length + google.length, 0)
    })
    await t.step('nobody else can use or read any of it', async () => {
      assertEquals((await fetch('http://localhost:9201', { method: 'POST', body: '{}', headers: { 'x-notify-secret': 'guess' } })).status, 404)
      for (const table of ['devices', 'alert_settings']) assert((await (await fetch(`${api}/rest/v1/${table}`, { headers: { Authorization: `Bearer ${b.token}` } })).json()).code)
      assert((await call('rest/v1/rpc/notice_targets', { p_message: room }, b.token)).status >= 400)
      assert((await call('rest/v1/rpc/register_device', { p_token: 'x'.repeat(40), p_kind: 'alert', p_platform: 'ios', p_app: 'x' })).status >= 400)
    })
    await t.step('only real addresses are taken', async () => {
      const odd = (p_token: string, p_app = 'com.example.pit', p_platform = 'ios') => call('rest/v1/rpc/register_device', { p_token, p_kind: 'alert', p_platform, p_app, p_test: true }, b.token)
      assertEquals((await odd('a'.repeat(64))).status, 204)
      for (const [token, app, platform] of [['../'.repeat(20)], ['a'.repeat(63) + '?'], ['a'.repeat(64) + '\n'], ['a'.repeat(64), 'com.x\r\ny: z'], ['a b'.repeat(20), 'com.x', 'android'], ['a'.repeat(19), 'com.x', 'android'], ['a'.repeat(22)]]) assertEquals((await odd(token, app, platform)).status, 400)
    })
    await t.step('ways for a call to get through', async () => {
      const ask = async (port: number, token = '') => { const r = await fetch(`http://localhost:${port}`, { method: 'POST', headers: { Authorization: `Bearer ${token}` } }); return { status: r.status, ...(await r.json()) } }
      assertEquals((await ask(9202)).status, 401)
      assertEquals((await ask(9202, b.token)).iceServers[0], { urls: ['turn:relay.example:3478'], username: 'u', credential: 'c' })
      for (let i = 0; i < 29; i++) await ask(9202, b.token)
      assert((await ask(9202, b.token)).iceServers[0].urls[0].startsWith('stun:'), 'thirty a day for each person')
      assert((await ask(9203, b.token)).iceServers[0].urls[0].startsWith('stun:'))
    })
  } finally {
    await sql.end()
    for (const child of [notify, routes, plain]) child.kill()
    await Promise.all(servers.map((s) => s.shutdown()))
  }
} })
