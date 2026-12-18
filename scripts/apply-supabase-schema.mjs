import { readFile } from 'node:fs/promises'
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import path from 'node:path'

const dbUrl = process.env.SUPABASE_DB_URL?.trim()
if (!dbUrl) {
  console.error('SUPABASE_DB_URL is not set')
  process.exit(1)
}

const schemaPath = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'database', 'schema.sql')
const sql = await readFile(schemaPath, 'utf8')

const result = spawnSync('psql', [dbUrl, '-v', 'ON_ERROR_STOP=1', '-f', schemaPath], {
  encoding: 'utf8',
  env: { ...process.env, PGSSLMODE: process.env.PGSSLMODE || 'require' }
})

if (result.error) {
  console.error(result.error.message)
  process.exit(1)
}

if (result.stdout) process.stdout.write(result.stdout)
if (result.stderr) process.stderr.write(result.stderr)
if (result.status !== 0) process.exit(result.status ?? 1)

console.log(`Applied ${schemaPath} (${sql.length} bytes)`)
