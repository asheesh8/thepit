import { createClient } from '@supabase/supabase-js'
import { notePasswordReset } from './passwordReset'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

const missingEnvMessage = 'Missing VITE_SUPABASE_URL or VITE_SUPABASE_ANON_KEY. Add them to your local env to connect The Pit.'

function missingResponse(data = null) {
  return { data, error: { message: missingEnvMessage } }
}

function createMissingBuilder() {
  const builder = {}
  const chain = () => builder
  const resolve = async () => missingResponse()

  ;[
    'select', 'insert', 'update', 'upsert', 'delete',
    'eq', 'neq', 'gt', 'gte', 'lt', 'lte', 'in', 'or',
    'order', 'limit', 'range', 'single', 'maybeSingle', 'match',
  ].forEach(method => {
    builder[method] = method === 'single' || method === 'maybeSingle' ? resolve : chain
  })
  builder.then = (onFulfilled, onRejected) => Promise.resolve(missingResponse([])).then(onFulfilled, onRejected)
  return builder
}

function createMissingSupabaseClient() {
  return {
    auth: {
      getSession: async () => ({ data: { session: null }, error: null }),
      onAuthStateChange: () => ({ data: { subscription: { unsubscribe: () => {} } } }),
      signInWithPassword: async () => missingResponse(),
      setSession: async () => missingResponse(),
      signUp: async () => missingResponse(),
      signInWithOAuth: async () => missingResponse(),
      signOut: async () => ({ error: null }),
    },
    functions: { invoke: async () => missingResponse() },
    rpc: async () => missingResponse(),
    from: () => createMissingBuilder(),
    storage: {
      from: () => ({
        upload: async () => missingResponse(),
        remove: async () => missingResponse(),
        getPublicUrl: () => ({ data: { publicUrl: '' } }),
      }),
    },
    channel: () => ({
      on: () => ({ subscribe: () => ({}) }),
      subscribe: () => ({}),
    }),
    removeChannel: () => {},
  }
}

notePasswordReset()

export const supabase = supabaseUrl && supabaseAnonKey
  ? createClient(supabaseUrl, supabaseAnonKey)
  : createMissingSupabaseClient()

/** The message a function sent back with its error, or the fallback. */
export async function functionErrorMessage(error, fallback) {
  const body = await error?.context?.json?.().catch(() => null)
  return body?.error || fallback
}
