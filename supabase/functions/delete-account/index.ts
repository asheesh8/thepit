// Deletes the signed-in person's account: the files they uploaded, then the account itself.
// Everything they wrote goes with it, because every table points back to the account.
import { createClient } from 'npm:@supabase/supabase-js@2.99.0'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

const reply = (status: number, body: unknown) =>
  Response.json(body, { status, headers: { ...cors, 'Cache-Control': 'no-store' } })

// Newer projects provide a dictionary of keys, older ones a single key.
function secretKey(): string {
  const keys = Deno.env.get('SUPABASE_SECRET_KEYS')
  return (keys ? JSON.parse(keys).default : undefined) ?? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return reply(405, { error: 'Use POST.' })

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, secretKey(), {
    auth: { persistSession: false, autoRefreshToken: false },
  })
  // Who is asking comes from the sign-in, never from the request.
  const token = req.headers.get('Authorization')?.replace(/^Bearer\s+/i, '') ?? ''
  const { data: { user } } = token ? await admin.auth.getUser(token) : { data: { user: null } }
  if (!user) return reply(401, { error: 'Sign in first.' })

  try {
    for (const [bucket, folder] of [['avatars', user.id], ['charts', user.id], ['charts', `posts/${user.id}`]]) {
      while (true) {
        const { data, error } = await admin.storage.from(bucket).list(folder, { limit: 100 })
        if (error) throw error
        if (!data.length) break
        const removed = await admin.storage.from(bucket).remove(data.map(file => `${folder}/${file.name}`))
        if (removed.error) throw removed.error
        if (!removed.data.length) throw new Error(`could not remove files in ${bucket}`)
      }
    }
    // This table is used by the website but isn't in schema.sql, so it may not go with the account by itself.
    const weekly = await admin.from('weekly_reviews').delete().eq('user_id', user.id)
    if (weekly.error && weekly.error.code !== 'PGRST205') throw weekly.error

    const { error } = await admin.auth.admin.deleteUser(user.id)
    if (error) throw error
    return reply(200, { deleted: true })
  } catch (error) {
    console.error('delete-account failed', error instanceof Error ? error.message : error)
    return reply(500, { error: 'The account could not be deleted right now. Try again later.' })
  }
})
