import { supabase } from './supabase'

/**
 * Guarantee a profile row exists for the current user.
 * Called on session load and before any write that depends on profiles FK.
 * Uses upsert so it's safe to call multiple times.
 */
export async function ensureProfile(session) {
  if (!session?.user) return

  const { id, email, user_metadata } = session.user
  const wanted = (user_metadata?.username || email?.split('@')[0] || '')
    .toLowerCase().replace(/[^a-z0-9_]/g, '').slice(0, 15)
  const fallbackUsername = wanted.length >= 3 ? wanted : `user_${id.slice(0, 8)}`

  const { data: existing } = await supabase
    .from('profiles')
    .select('id, username')
    .eq('id', id)
    .maybeSingle()

  if (existing) return existing

  // Profile missing — create it now
  const { data, error } = await supabase
    .from('profiles')
    .insert({ id, username: fallbackUsername })
    .select()
    .single()

  if (error?.code === '23505') {
    // Username collision — append short uid suffix
    const safe = `${fallbackUsername}_${id.slice(0, 5)}`
    await supabase
      .from('profiles')
      .insert({ id, username: safe })
  }

  return data
}
