import { createClient } from '@supabase/supabase-js'

function normalizeSupabaseUrl(rawUrl) {
  if (!rawUrl) return ''
  return rawUrl.replace(/\/+$/, '').replace(/\/rest\/v1$/, '')
}

const supabaseUrl = normalizeSupabaseUrl(import.meta.env.VITE_SUPABASE_URL)
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

if (!supabaseUrl || !supabaseAnonKey) {
  throw new Error('Missing VITE_SUPABASE_URL or VITE_SUPABASE_ANON_KEY')
}

const sessionRequests = new Set()

// Tracks data requests made with a signed-in user's token so sign out can cancel them.
const sessionFetch = (input, init = {}) => {
  const url = typeof input === 'string' ? input : input?.url || String(input)
  const authorization = new Headers(init.headers || input?.headers || {}).get('Authorization')
  if (url.includes('/auth/v1/') || !authorization || authorization === `Bearer ${supabaseAnonKey}`) {
    return fetch(input, init)
  }

  const method = String(init.method || 'GET').toUpperCase()
  const cancellable = method === 'GET' || method === 'HEAD' || url.includes('/rest/v1/rpc/')
  if (!cancellable) return fetch(input, init)

  const controller = new AbortController()
  const outer = init.signal
  if (outer?.aborted) controller.abort(outer.reason)
  else outer?.addEventListener('abort', () => controller.abort(outer.reason), { once: true })
  sessionRequests.add(controller)
  return fetch(input, { ...init, signal: controller.signal }).finally(() => {
    sessionRequests.delete(controller)
  })
}

export const abortSessionRequests = () => {
  for (const controller of sessionRequests) controller.abort()
  sessionRequests.clear()
}

export const supabase = createClient(supabaseUrl, supabaseAnonKey, {
  global: { fetch: sessionFetch }
})

export const onAuthStateChange = (callback) => {
  return supabase.auth.onAuthStateChange(callback)
}

export const getCurrentUser = () => {
  return supabase.auth.getUser()
}

export const signOut = () => {
  return supabase.auth.signOut()
}

// supabase.auth.signOut() leaves the stored session in place when the server
// session is already gone, including with scope: 'local'. Clear it ourselves.
export const clearPersistedSession = () => {
  const key = supabase.auth.storageKey
  if (!key) return
  const stores = []
  try {
    if (globalThis.localStorage) stores.push(globalThis.localStorage)
  } catch {
    // Storage can throw when the browser blocks it.
  }
  try {
    if (globalThis.sessionStorage) stores.push(globalThis.sessionStorage)
  } catch {
    // Same as localStorage.
  }
  for (const store of stores) {
    store.removeItem(key)
    store.removeItem(`${key}-code-verifier`)
    store.removeItem(`${key}-user`)
  }
}
