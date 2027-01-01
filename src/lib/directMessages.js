import { supabase } from './supabase'

// The oldest chat wins, so both people always land in the same one.
async function findDm(userId, peerId) {
  const { data, error } = await supabase
    .from('live_rooms')
    .select('id')
    .eq('room_type', 'dm')
    .or(`and(host_id.eq.${userId},dm_peer_id.eq.${peerId}),and(host_id.eq.${peerId},dm_peer_id.eq.${userId})`)
    .order('created_at')
    .order('id')
    .limit(1)
  return { id: data?.[0]?.id, error }
}

// Opens the chat between two people, creating it the first time.
export async function findOrCreateDm(userId, peer) {
  const existing = await findDm(userId, peer.id)
  if (existing.id || existing.error) return existing

  const { data, error } = await supabase
    .from('live_rooms')
    .insert({
      title: `DM:${[userId, peer.id].sort().join(':')}`,
      room_type: 'dm',
      is_public: false,
      room_password: '',
      host_id: userId,
      dm_peer_id: peer.id,
      status: 'live',
      agenda: `Direct message with @${peer.username}`,
    })
    .select('id')
    .single()
  // The other person opened it at the same moment.
  if (error?.code === '23505') return findDm(userId, peer.id)
  return { id: data?.id, error }
}
