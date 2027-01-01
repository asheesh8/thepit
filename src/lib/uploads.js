import { supabase } from './supabase'

/** Deletes an uploaded chart or picture, given its public link. */
export async function removeUpload(url) {
  const match = url?.match(/\/storage\/v1\/object\/public\/(charts|avatars)\/([^?#]+)/)
  if (!match) return { error: null }
  const { error } = await supabase.storage.from(match[1]).remove([decodeURIComponent(match[2])])
  return { error }
}
