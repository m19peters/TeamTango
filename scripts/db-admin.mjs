import { createClient } from '@supabase/supabase-js'

export function requireEnv(name) {
  const value = process.env[name]?.trim()
  if (!value) {
    throw new Error(`${name} is not set`)
  }
  return value
}

export function supabaseUrl() {
  return requireEnv('VITE_SUPABASE_URL').replace(/\/+$/, '').replace(/\/rest\/v1$/, '')
}

export function createAdminClient() {
  return createClient(supabaseUrl(), requireEnv('SUPABASE_SERVICE_ROLE_KEY'), {
    auth: { autoRefreshToken: false, persistSession: false }
  })
}

export function createAnonClient() {
  return createClient(supabaseUrl(), requireEnv('VITE_SUPABASE_ANON_KEY'), {
    auth: { autoRefreshToken: false, persistSession: false }
  })
}

export function keepLoginEmails() {
  return [
    requireEnv('TEST_LOGIN_EMAIL').toLowerCase(),
    requireEnv('TEST_GUARDIAN_LOGIN').toLowerCase()
  ]
}

export function seedAccountPassword() {
  return process.env.SEED_ACCOUNT_PASSWORD?.trim() || requireEnv('TEST_LOGIN_PASSWORD')
}

export async function listAllUsers(admin) {
  const users = []
  let page = 1
  while (true) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 200 })
    if (error) throw error
    const batch = data?.users || []
    users.push(...batch)
    if (batch.length < 200) break
    page += 1
  }
  return users
}

export async function deleteAllRows(admin, table, column = 'id') {
  const { error, count } = await admin.from(table).delete({ count: 'exact' }).not(column, 'is', null)
  if (error) throw new Error(`${table}: ${error.message}`)
  return count ?? 0
}

export async function countRows(admin, table, column = 'id') {
  const { count, error } = await admin.from(table).select(column, { count: 'exact', head: true })
  if (error) throw new Error(`${table}: ${error.message}`)
  return count ?? 0
}

export async function fetchAll(admin, table, columns) {
  const pageSize = 1000
  const rows = []
  let from = 0
  while (true) {
    const { data, error } = await admin.from(table).select(columns).range(from, from + pageSize - 1)
    if (error) throw new Error(`${table}: ${error.message}`)
    rows.push(...(data || []))
    if (!data || data.length < pageSize) break
    from += pageSize
  }
  return rows
}

export async function insertInChunks(admin, table, rows, chunkSize = 200) {
  const inserted = []
  for (let i = 0; i < rows.length; i += chunkSize) {
    const chunk = rows.slice(i, i + chunkSize)
    const { data, error } = await admin.from(table).insert(chunk).select('*')
    if (error) throw new Error(`${table} insert: ${error.message}`)
    inserted.push(...(data || []))
  }
  return inserted
}

export async function upsertInChunks(admin, table, rows, onConflict, chunkSize = 200) {
  const saved = []
  for (let i = 0; i < rows.length; i += chunkSize) {
    const chunk = rows.slice(i, i + chunkSize)
    const { data, error } = await admin.from(table).upsert(chunk, { onConflict }).select('*')
    if (error) throw new Error(`${table} upsert: ${error.message}`)
    saved.push(...(data || []))
  }
  return saved
}
