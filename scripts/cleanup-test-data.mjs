// Remove current TeamTango app data while keeping schema, sports, storage
// buckets, and the two existing test logins.
// Safe to re-run. Does not create or drop database objects.

import {
  countRows,
  createAdminClient,
  deleteAllRows,
  keepLoginEmails,
  listAllUsers
} from './db-admin.mjs'

const DATA_TABLES = [
  ['feed_reads', 'user_id'],
  ['feed_reactions', 'id'],
  ['feed_posts', 'id'],
  ['notifications', 'id'],
  ['follows', 'id'],
  ['assignment_hides', 'user_id'],
  ['staff_invites', 'id'],
  ['opponent_invites', 'id'],
  ['team_join_requests', 'id'],
  ['group_messages', 'id'],
  ['group_conversation_members', 'conversation_id'],
  ['group_conversations', 'id'],
  ['direct_messages', 'id'],
  ['direct_conversation_members', 'conversation_id'],
  ['direct_conversations', 'id'],
  ['tournament_messages', 'id'],
  ['tournament_reports', 'id'],
  ['tournament_blocks', 'id'],
  ['tournament_conversations', 'id'],
  ['team_messages', 'id'],
  ['team_reports', 'id'],
  ['team_blocks', 'id'],
  ['match_requests', 'id'],
  ['team_interactions', 'id'],
  ['player_invite_players', 'invite_id'],
  ['player_invite_teams', 'invite_id'],
  ['player_invites', 'id'],
  ['player_users', 'id'],
  ['team_roster', 'id'],
  ['players', 'id'],
  ['team_games', 'id'],
  ['games', 'id'],
  ['team_availability', 'id'],
  ['team_staff', 'id'],
  ['tournament_staff', 'id'],
  ['teams', 'id'],
  ['tournaments', 'id']
]

async function emptyStorageBucket(admin, bucket) {
  const { data, error } = await admin.storage.from(bucket).list('', { limit: 1000 })
  if (error) {
    console.warn(`Storage list skipped for ${bucket}: ${error.message}`)
    return 0
  }
  const paths = []
  for (const entry of data || []) {
    if (entry.id) {
      paths.push(entry.name)
      continue
    }
    const nested = await admin.storage.from(bucket).list(entry.name, { limit: 1000 })
    for (const child of nested.data || []) {
      if (child.id) paths.push(`${entry.name}/${child.name}`)
      else {
        const deeper = await admin.storage.from(bucket).list(`${entry.name}/${child.name}`, { limit: 1000 })
        for (const file of deeper.data || []) {
          if (file.id) paths.push(`${entry.name}/${child.name}/${file.name}`)
        }
      }
    }
  }
  if (!paths.length) return 0
  const removed = await admin.storage.from(bucket).remove(paths)
  if (removed.error) {
    console.warn(`Storage delete skipped for ${bucket}: ${removed.error.message}`)
    return 0
  }
  return paths.length
}

async function main() {
  const admin = createAdminClient()
  const keep = new Set(keepLoginEmails())
  const users = await listAllUsers(admin)
  const keptUsers = users.filter(user => keep.has((user.email || '').toLowerCase()))
  if (keptUsers.length !== keep.size) {
    const found = keptUsers.map(user => user.email).join(', ') || 'none'
    throw new Error(`Expected both test logins to exist. Found: ${found}`)
  }

  console.log('Keeping test logins:')
  for (const user of keptUsers) {
    console.log(`  ${user.email}`)
  }

  for (const [table, column] of DATA_TABLES) {
    const removed = await deleteAllRows(admin, table, column)
    console.log(`Cleared ${table}: ${removed}`)
  }

  let deletedUsers = 0
  for (const user of users) {
    const email = (user.email || '').toLowerCase()
    if (keep.has(email)) continue
    const { error } = await admin.auth.admin.deleteUser(user.id)
    if (error) throw new Error(`Could not delete ${email || user.id}: ${error.message}`)
    deletedUsers += 1
  }
  console.log(`Deleted leftover Auth users: ${deletedUsers}`)

  const logos = await emptyStorageBucket(admin, 'team-logos')
  const avatars = await emptyStorageBucket(admin, 'profile-avatars')
  console.log(`Removed stored files: team-logos ${logos}, profile-avatars ${avatars}`)

  const remainingUsers = await listAllUsers(admin)
  const remainingEmails = remainingUsers.map(user => (user.email || '').toLowerCase()).sort()
  const expected = [...keep].sort()
  if (remainingEmails.join('|') !== expected.join('|')) {
    throw new Error(`Auth users after cleanup: ${remainingEmails.join(', ')}`)
  }

  const summary = {
    users: remainingUsers.length,
    profiles: await countRows(admin, 'user_profiles'),
    sports: await countRows(admin, 'sports'),
    teams: await countRows(admin, 'teams'),
    tournaments: await countRows(admin, 'tournaments'),
    players: await countRows(admin, 'players'),
    invites: await countRows(admin, 'player_invites')
  }
  console.log('Cleanup complete', summary)
}

main().catch(error => {
  console.error(error.message || error)
  process.exit(1)
})
