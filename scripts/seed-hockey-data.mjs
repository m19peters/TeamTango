// Seed hockey teams, staff, players, and tournaments for the current setup.
// Safe to re-run: records are matched by stable seed emails, team names, and
// tournament names. Auth users are created already confirmed. This script
// does not send signup confirmation email.

import {
  countRows,
  createAdminClient,
  createAnonClient,
  fetchAll,
  keepLoginEmails,
  listAllUsers,
  seedAccountPassword
} from './db-admin.mjs'

const SEASON = '2026-27'
const SEASON_YEAR = 2026
const AGES_8_TO_14 = ['8U', '10U', '12U', '14U']
const AGES_10_TO_14 = ['10U', '12U', '14U']
const AGES_10_TO_16 = ['10U', '12U', '14U', '16U']
const AGES_8_TO_16 = ['8U', '10U', '12U', '14U', '16U']

const FIRST_NAMES = [
  'Matt', 'Luke', 'Ryan', 'Noah', 'Owen', 'Caleb', 'Jonah', 'Eli', 'Nathan', 'Cole',
  'Jack', 'Henry', 'Samuel', 'Benjamin', 'Isaac', 'Leo', 'Miles', 'Adrian', 'Julian', 'Marcus',
  'Claire', 'Hannah', 'Elena', 'Nora', 'Paige', 'Sophie', 'Lila', 'Greta', 'Ivy', 'Ruby',
  'Aaron', 'Derek', 'Colin', 'Grant', 'Blake', 'Trevor', 'Simon', 'Wesley', 'Patrick', 'Damian',
  'Molly', 'Erin', 'Kara', 'Brooke', 'Tessa', 'Quinn', 'Sabrina', 'Meredith', 'Leah', 'Faith'
]

const LAST_NAMES = [
  'Keller', 'Brennan', 'Novak', 'Hartman', 'Sullivan', 'Duffy', 'Callahan', 'Moran', 'Becker', 'Schultz',
  'Phelps', 'Dalton', 'Reeves', 'Nash', 'Corbett', 'Lang', 'Hoffman', 'Krieger', 'Vogel', 'Bauer',
  'Sweeney', 'McKenna', 'Doherty', 'Farrell', 'Keating', 'Rowan', 'Ellis', 'Porter', 'Hammond', 'Griffin',
  'Walsh', 'Barrett', 'Conway', 'Madden', 'Foley', 'Shea', 'Quinn', 'Brennan', 'Hogan', 'Casey',
  'Lambert', 'Mercer', 'Hollis', 'Adler', 'Brandt', 'Keller', 'Steiner', 'Roth', 'Klein', 'Frost'
]

const ORGANIZATIONS = [
  { name: 'Strongsville Mustangs', slug: 'strongsville-mustangs', city: 'Strongsville', state: 'OH', zip: '44136', venue: 'Strongsville Ice Arena', lat: 41.3145, lng: -81.8357, phone: '4405550101', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Ice Rumble', tournamentCity: 'Strongsville', tournamentLat: 41.3145, tournamentLng: -81.8357 },
  { name: 'Parma Flyers', slug: 'parma-flyers', city: 'Parma', state: 'OH', zip: '44129', venue: 'Parma Ice Arena', lat: 41.4048, lng: -81.7229, phone: '4405550102', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Frozen Faceoff', tournamentCity: 'Parma', tournamentLat: 41.4048, tournamentLng: -81.7229 },
  { name: 'Winterhurst Warriors', slug: 'winterhurst-warriors', city: 'Lakewood', state: 'OH', zip: '44107', venue: 'Winterhurst Ice Arena', lat: 41.482, lng: -81.7982, phone: '2165550103', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Winter Classic', tournamentCity: 'Lakewood', tournamentLat: 41.482, tournamentLng: -81.7982 },
  { name: 'North Olmsted HC', slug: 'north-olmsted-hc', city: 'North Olmsted', state: 'OH', zip: '44070', venue: 'North Olmsted Recreation Complex', lat: 41.4156, lng: -81.9235, phone: '4405550104', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Blue Line Bash', tournamentCity: 'North Olmsted', tournamentLat: 41.4156, tournamentLng: -81.9235 },
  { name: 'Elyria Panthers', slug: 'elyria-panthers', city: 'Elyria', state: 'OH', zip: '44035', venue: 'Elyria Ice Arena', lat: 41.3684, lng: -82.1076, phone: '4405550105', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Pond Hockey Showdown', tournamentCity: 'Elyria', tournamentLat: 41.3684, tournamentLng: -82.1076 },
  { name: 'Mentor Cardinals', slug: 'mentor-cardinals', city: 'Mentor', state: 'OH', zip: '44060', venue: 'Mentor Ice Arena', lat: 41.6662, lng: -81.3396, phone: '4405550106', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Hat Trick Havoc', tournamentCity: 'Mentor', tournamentLat: 41.6662, tournamentLng: -81.3396 },
  { name: 'Lake Erie Panthers', slug: 'lake-erie-panthers', city: 'Cleveland', state: 'OH', zip: '44113', venue: 'The Pond at Mall C', lat: 41.4993, lng: -81.6944, phone: '2165550107', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Slapshot Stampede', tournamentCity: 'Cleveland', tournamentLat: 41.4993, tournamentLng: -81.6944 },
  { name: 'Gilmore Gladiators', slug: 'gilmore-gladiators', city: 'Shaker Heights', state: 'OH', zip: '44122', venue: 'Thornton Park Ice Arena', lat: 41.4739, lng: -81.5371, phone: '2165550108', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Crease Crusher', tournamentCity: 'Shaker Heights', tournamentLat: 41.4739, tournamentLng: -81.5371 },
  { name: 'Team Ohio', slug: 'team-ohio', city: 'Cleveland', state: 'OH', zip: '44114', venue: 'Cleveland Ice Arena', lat: 41.505, lng: -81.69, phone: '2165550109', levels: ['AA'], ages: AGES_10_TO_14, tournament: 'Power Play Party', tournamentCity: 'Independence', tournamentLat: 41.3687, tournamentLng: -81.6379 },
  { name: 'Cleveland Barons', slug: 'cleveland-barons', city: 'Cleveland', state: 'OH', zip: '44115', venue: 'Brooklyn Ice Arena', lat: 41.434, lng: -81.725, phone: '2165550110', levels: ['AAA', 'AA'], ages: AGES_10_TO_16, tournament: 'Breakaway Bowl', tournamentCity: 'Brooklyn', tournamentLat: 41.4348, tournamentLng: -81.7354 },
  { name: 'Pens Elite', slug: 'pens-elite', city: 'Pittsburgh', state: 'PA', zip: '15219', venue: 'UPMC Lemieux Sports Complex', lat: 40.4406, lng: -79.9959, phone: '4125550111', levels: ['AAA'], ages: AGES_10_TO_16, tournament: 'Five Hole Festival', tournamentCity: 'Cranberry Township', tournamentLat: 40.6845, tournamentLng: -80.1070 },
  { name: 'Beaver Bobcats', slug: 'beaver-bobcats', city: 'Beaver', state: 'PA', zip: '15009', venue: 'Beaver County Ice Arena', lat: 40.6953, lng: -80.3048, phone: '7245550112', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Neutral Zone Night', tournamentCity: 'Beaver', tournamentLat: 40.6953, tournamentLng: -80.3048 },
  { name: 'North Pittsburgh Wildcats', slug: 'north-pittsburgh-wildcats', city: 'Wexford', state: 'PA', zip: '15090', venue: 'Ice Castle Wexford', lat: 40.6265, lng: -80.0556, phone: '7245550113', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Overtime Open', tournamentCity: 'Wexford', tournamentLat: 40.6265, tournamentLng: -80.0556 },
  { name: 'South Pittsburgh Rebellion', slug: 'south-pittsburgh-rebellion', city: 'Bethel Park', state: 'PA', zip: '15102', venue: 'IceoPlex Southpointe', lat: 40.3276, lng: -80.0395, phone: '4125550114', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Penalty Box Bash', tournamentCity: 'Bethel Park', tournamentLat: 40.3276, tournamentLng: -80.0395 },
  { name: 'Mount Lebanon Bees', slug: 'mount-lebanon-bees', city: 'Mount Lebanon', state: 'PA', zip: '15228', venue: 'Mount Lebanon Recreation Center', lat: 40.3554, lng: -80.0495, phone: '4125550115', levels: ['AA', 'A'], ages: AGES_8_TO_14, tournament: 'Icing Invitational', tournamentCity: 'Mount Lebanon', tournamentLat: 40.3554, tournamentLng: -80.0495 },
  { name: 'Erie Jr Otters', slug: 'erie-jr-otters', city: 'Erie', state: 'PA', zip: '16501', venue: 'Erie Ice Arena', lat: 42.1292, lng: -80.0851, phone: '8145550116', levels: ['AA'], ages: AGES_8_TO_16, tournament: 'Faceoff Frenzy', tournamentCity: 'Erie', tournamentLat: 42.1292, tournamentLng: -80.0851 },
  { name: 'Erie Lions', slug: 'erie-lions', city: 'Erie', state: 'PA', zip: '16507', venue: 'Family First Sports Park', lat: 42.110, lng: -80.070, phone: '8145550117', levels: ['A'], ages: AGES_8_TO_16, tournament: 'Board Battle', tournamentCity: 'Erie', tournamentLat: 42.1292, tournamentLng: -80.0851 }
]

const DIRECTOR_TOURNAMENTS = [
  { phrase: 'Mitten Mash', city: 'Akron', state: 'OH', venue: 'Akron Ice Arena', lat: 41.0814, lng: -81.5190 },
  { phrase: 'Barn Burner', city: 'Youngstown', state: 'OH', venue: 'Youngstown Ice Arena', lat: 41.0998, lng: -80.6495 },
  { phrase: 'Crossbar Clash', city: 'Columbus', state: 'OH', venue: 'Chiller Ice Rink', lat: 39.9612, lng: -82.9988 },
  { phrase: 'Dangle Derby', city: 'Toledo', state: 'OH', venue: 'Toledo Ice Arena', lat: 41.6528, lng: -83.5379 },
  { phrase: 'Top Shelf Tilt', city: 'Canton', state: 'OH', venue: 'Center Ice Arena', lat: 40.7989, lng: -81.3784 },
  { phrase: 'Glass Cleaner Cup', city: 'Buffalo', state: 'NY', venue: 'HarborCenter', lat: 42.8864, lng: -78.8784 },
  { phrase: 'One Timer Open', city: 'Detroit', state: 'MI', venue: 'Suburban Ice', lat: 42.3314, lng: -83.0458 },
  { phrase: 'Empty Net Invitational', city: 'Sandusky', state: 'OH', venue: 'Sandusky Ice Pavilion', lat: 41.4489, lng: -82.7080 },
  { phrase: 'Bench Boss Bash', city: 'Findlay', state: 'OH', venue: 'Findlay Ice Arena', lat: 41.0442, lng: -83.6499 },
  { phrase: 'Blue Paint Open', city: 'Johnstown', state: 'PA', venue: 'Pasquerilla Ice Arena', lat: 40.3267, lng: -78.9220 }
]

function slugEmail(local) {
  return `${local}@example.com`.toLowerCase()
}

function personName(index) {
  return {
    first_name: FIRST_NAMES[index % FIRST_NAMES.length],
    last_name: LAST_NAMES[Math.floor(index / FIRST_NAMES.length) % LAST_NAMES.length]
  }
}

function mhrFor(level, teamIndex, aIndex) {
  if (level === 'AAA') return Number((94.6 + (teamIndex % 9) * 0.1).toFixed(1))
  if (level === 'AA') return Number((84.5 + (teamIndex % 11) * 0.1).toFixed(1))
  return 70 + (aIndex % 16)
}

function tournamentDates(index) {
  const start = new Date(Date.UTC(2027, 0, 8 + index * 3))
  const end = new Date(start)
  end.setUTCDate(start.getUTCDate() + 2)
  return {
    start_date: start.toISOString().slice(0, 10),
    end_date: end.toISOString().slice(0, 10)
  }
}

function buildTeams() {
  const teams = []
  for (const org of ORGANIZATIONS) {
    for (const level of org.levels) {
      for (const age of org.ages) {
        teams.push({
          org,
          level,
          age,
          name: `${org.name} ${age} ${level}`
        })
      }
    }
  }
  return teams
}

async function ensureUser(admin, usersByEmail, { email, password, accountKind, firstName, lastName }) {
  const existing = usersByEmail.get(email)
  let userId = existing?.id
  if (!userId) {
    const { data, error } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { account_kind: accountKind }
    })
    if (error) throw new Error(`createUser ${email}: ${error.message}`)
    userId = data.user.id
    usersByEmail.set(email, data.user)
  } else {
    const { error } = await admin.auth.admin.updateUserById(userId, {
      password,
      email_confirm: true,
      user_metadata: { account_kind: accountKind }
    })
    if (error) throw new Error(`updateUser ${email}: ${error.message}`)
  }

  const { error: profileError } = await admin.from('user_profiles').update({
    email,
    first_name: firstName,
    last_name: lastName,
    account_kind: accountKind
  }).eq('id', userId)
  if (profileError) throw new Error(`profile ${email}: ${profileError.message}`)
  return userId
}

async function findUserIdByEmail(admin, email) {
  const { data, error } = await admin.from('user_profiles').select('id').eq('email', email).maybeSingle()
  if (error) throw error
  return data?.id || null
}

async function upsertTeam(admin, hockeyId, managerId, spec, teamIndex, aIndex) {
  const payload = {
    user_id: managerId,
    name: spec.name,
    sport_id: hockeyId,
    age_group: spec.age,
    skill_level: spec.level,
    phone: spec.org.phone,
    city: spec.org.city,
    state: spec.org.state,
    zip: spec.org.zip,
    home_venue: spec.org.venue,
    venue_address: `${spec.org.venue}, ${spec.org.city}, ${spec.org.state}`,
    description: `${spec.org.name} ${spec.age} ${spec.level} for the ${SEASON} season.`,
    status: 'Active',
    active: true,
    latitude: spec.org.lat,
    longitude: spec.org.lng,
    geocoded_at: new Date().toISOString(),
    geocoding_failed: false,
    season: SEASON,
    season_year: SEASON_YEAR,
    sport_details: { mhr: mhrFor(spec.level, teamIndex, aIndex) },
    requires_guardian: true,
    requires_guardian_confirmed: true
  }

  const { data: existing, error: findError } = await admin
    .from('teams')
    .select('id')
    .eq('name', spec.name)
    .eq('season', SEASON)
    .maybeSingle()
  if (findError) throw findError

  if (existing?.id) {
    const { data, error } = await admin.from('teams').update(payload).eq('id', existing.id).select('id, name').single()
    if (error) throw new Error(`update team ${spec.name}: ${error.message}`)
    return data
  }

  const { data, error } = await admin.from('teams').insert([payload]).select('id, name').single()
  if (error) throw new Error(`insert team ${spec.name}: ${error.message}`)
  return data
}

async function upsertStaff(admin, table, match, row) {
  let query = admin.from(table).select('id')
  for (const [key, value] of Object.entries(match)) query = query.eq(key, value)
  const { data: existing, error: findError } = await query.maybeSingle()
  if (findError) throw findError
  if (existing?.id) {
    const { error } = await admin.from(table).update(row).eq('id', existing.id)
    if (error) throw error
    return
  }
  const { error } = await admin.from(table).insert([row])
  if (error) throw error
}

async function upsertPlayer(admin, cache, email, player) {
  const existing = cache.playersByEmail.get(email)
  if (existing?.id) {
    if (existing.first_name !== player.first_name || existing.last_name !== player.last_name) {
      const { error } = await admin.from('players').update(player).eq('id', existing.id)
      if (error) throw error
    }
    return existing.id
  }
  const { data, error } = await admin.from('players').insert([{ ...player, email }]).select('id, email, first_name, last_name').single()
  if (error) throw new Error(`player ${email}: ${error.message}`)
  cache.playersByEmail.set(email, data)
  return data.id
}

async function upsertRoster(admin, cache, teamId, playerId, jersey) {
  const key = `${teamId}:${playerId}`
  const existing = cache.rosterByKey.get(key)
  if (existing?.id) {
    if (existing.jersey_number !== jersey) {
      const { error } = await admin.from('team_roster').update({ jersey_number: jersey }).eq('id', existing.id)
      if (error) throw error
    }
    return
  }
  const { data, error } = await admin.from('team_roster').insert([{ team_id: teamId, player_id: playerId, jersey_number: jersey }]).select('id, team_id, player_id, jersey_number').single()
  if (error) throw error
  cache.rosterByKey.set(key, data)
}

async function upsertTournament(admin, hockeyId, ownerId, spec) {
  const payload = {
    user_id: ownerId,
    name: spec.name,
    sport_id: hockeyId,
    start_date: spec.start_date,
    end_date: spec.end_date,
    city: spec.city,
    state: spec.state,
    venue: spec.venue,
    registration: 'Register with the tournament director.',
    details: spec.details,
    published: true,
    latitude: spec.lat ?? null,
    longitude: spec.lng ?? null,
    geocoded_at: spec.lat && spec.lng ? new Date().toISOString() : null,
    geocoding_failed: false
  }
  const { data: existing, error: findError } = await admin.from('tournaments').select('id').eq('name', spec.name).maybeSingle()
  if (findError) throw findError
  if (existing?.id) {
    const { data, error } = await admin.from('tournaments').update(payload).eq('id', existing.id).select('id').single()
    if (error) throw error
    return data.id
  }
  const { data, error } = await admin.from('tournaments').insert([payload]).select('id').single()
  if (error) throw new Error(`tournament ${spec.name}: ${error.message}`)
  return data.id
}

async function rosterPlayerByJersey(admin, teamId, jersey) {
  const { data: rosterRow, error: rosterError } = await admin
    .from('team_roster')
    .select('player_id')
    .eq('team_id', teamId)
    .eq('jersey_number', jersey)
    .single()
  if (rosterError) throw rosterError
  const { data: player, error: playerError } = await admin
    .from('players')
    .select('id, first_name, last_name')
    .eq('id', rosterRow.player_id)
    .single()
  if (playerError) throw playerError
  return { player_id: player.id, first_name: player.first_name, last_name: player.last_name }
}

async function linkPlayerUser(admin, playerId, userId, relationship) {
  const { data: existing, error: findError } = await admin
    .from('player_users')
    .select('id')
    .eq('player_id', playerId)
    .eq('user_id', userId)
    .maybeSingle()
  if (findError) throw findError
  if (existing?.id) return
  const { error } = await admin.from('player_users').insert([{ player_id: playerId, user_id: userId, relationship }])
  if (error) throw error
}

async function main() {
  const admin = createAdminClient()
  const password = seedAccountPassword()
  const [managerTestEmail, guardianTestEmail] = keepLoginEmails()
  const teamSpecs = buildTeams()
  if (teamSpecs.length !== 121) {
    throw new Error(`Expected 121 teams, built ${teamSpecs.length}`)
  }

  const { data: hockey, error: hockeyError } = await admin.from('sports').select('id').eq('name', 'Hockey').single()
  if (hockeyError) throw hockeyError

  const users = await listAllUsers(admin)
  const usersByEmail = new Map(users.map(user => [(user.email || '').toLowerCase(), user]))
  const managerTestId = await findUserIdByEmail(admin, managerTestEmail)
  const guardianTestId = await findUserIdByEmail(admin, guardianTestEmail)
  if (!managerTestId || !guardianTestId) {
    throw new Error('Both existing test logins must be present before seeding')
  }

  const staffIds = {}
  let nameIndex = 0
  for (const org of ORGANIZATIONS) {
    const managerName = personName(nameIndex++)
    const coachA = personName(nameIndex++)
    const coachB = personName(nameIndex++)
    const guardianName = personName(nameIndex++)
    staffIds[org.slug] = {
      manager: await ensureUser(admin, usersByEmail, {
        email: slugEmail(`seed.manager.${org.slug}`),
        password,
        accountKind: 'manager',
        firstName: managerName.first_name,
        lastName: managerName.last_name
      }),
      coachA: await ensureUser(admin, usersByEmail, {
        email: slugEmail(`seed.coach.a.${org.slug}`),
        password,
        accountKind: 'manager',
        firstName: coachA.first_name,
        lastName: coachA.last_name
      }),
      coachB: await ensureUser(admin, usersByEmail, {
        email: slugEmail(`seed.coach.b.${org.slug}`),
        password,
        accountKind: 'manager',
        firstName: coachB.first_name,
        lastName: coachB.last_name
      }),
      guardian: await ensureUser(admin, usersByEmail, {
        email: slugEmail(`seed.guardian.${org.slug}`),
        password,
        accountKind: 'player',
        firstName: guardianName.first_name,
        lastName: guardianName.last_name
      })
    }
    console.log(`Staff ready for ${org.name}`)
  }

  const directorName = personName(nameIndex++)
  const directorId = await ensureUser(admin, usersByEmail, {
    email: slugEmail('seed.director.hockeytime'),
    password,
    accountKind: 'manager',
    firstName: directorName.first_name,
    lastName: directorName.last_name
  })

  const cache = {
    playersByEmail: new Map((await fetchAll(admin, 'players', 'id, email, first_name, last_name')).map(row => [row.email, row])),
    rosterByKey: new Map((await fetchAll(admin, 'team_roster', 'id, team_id, player_id, jersey_number')).map(row => [`${row.team_id}:${row.player_id}`, row]))
  }

  const teamsByOrg = {}
  let aIndex = 0
  for (const [teamIndex, spec] of teamSpecs.entries()) {
    const staff = staffIds[spec.org.slug]
    const team = await upsertTeam(admin, hockey.id, staff.manager, spec, teamIndex, spec.level === 'A' ? aIndex++ : 0)
    await upsertStaff(admin, 'team_staff', { team_id: team.id, user_id: staff.manager }, { team_id: team.id, user_id: staff.manager, role: 'manager' })
    await upsertStaff(admin, 'team_staff', { team_id: team.id, user_id: staff.coachA }, { team_id: team.id, user_id: staff.coachA, role: 'coach' })
    await upsertStaff(admin, 'team_staff', { team_id: team.id, user_id: staff.coachB }, { team_id: team.id, user_id: staff.coachB, role: 'coach' })
    if (!teamsByOrg[spec.org.slug]) teamsByOrg[spec.org.slug] = []
    teamsByOrg[spec.org.slug].push({ ...team, spec })

    for (let n = 1; n <= 15; n += 1) {
      const playerName = personName(nameIndex++)
      const email = slugEmail(`seed.player.${spec.org.slug}.${spec.age.toLowerCase()}.${spec.level.toLowerCase()}.${n}`)
      const playerId = await upsertPlayer(admin, cache, email, {
        first_name: playerName.first_name,
        last_name: playerName.last_name,
        created_by: staff.manager
      })
      await upsertRoster(admin, cache, team.id, playerId, String(n))
    }
    if ((teamIndex + 1) % 10 === 0) console.log(`Seeded ${teamIndex + 1} teams`)
  }

  for (const org of ORGANIZATIONS) {
    const orgTeams = teamsByOrg[org.slug]
    for (let i = 0; i < orgTeams.length; i += 2) {
      const left = orgTeams[i]
      const right = orgTeams[i + 1] || orgTeams[0]
      const overlapName = personName(nameIndex++)
      const email = slugEmail(`seed.overlap.${org.slug}.${i}`)
      const playerId = await upsertPlayer(admin, cache, email, {
        first_name: overlapName.first_name,
        last_name: overlapName.last_name,
        created_by: staffIds[org.slug].manager
      })
      await upsertRoster(admin, cache, left.id, playerId, '16')
      await upsertRoster(admin, cache, right.id, playerId, '16')
    }

    for (const team of orgTeams) {
      const rosterPlayer = await rosterPlayerByJersey(admin, team.id, '1')
      await linkPlayerUser(admin, rosterPlayer.player_id, staffIds[org.slug].guardian, 'guardian')
      const loginEmail = slugEmail(`seed.playerlogin.${team.spec.org.slug}.${team.spec.age.toLowerCase()}.${team.spec.level.toLowerCase()}`)
      const playerUserId = await ensureUser(admin, usersByEmail, {
        email: loginEmail,
        password,
        accountKind: 'player',
        firstName: rosterPlayer.first_name,
        lastName: rosterPlayer.last_name
      })
      await linkPlayerUser(admin, rosterPlayer.player_id, playerUserId, 'player')
    }
  }

  const strongsvilleFirst = teamsByOrg['strongsville-mustangs'][0]
  await upsertStaff(
    admin,
    'team_staff',
    { team_id: strongsvilleFirst.id, user_id: managerTestId },
    { team_id: strongsvilleFirst.id, user_id: managerTestId, role: 'manager' }
  )
  const strongsvillePlayer = await rosterPlayerByJersey(admin, strongsvilleFirst.id, '2')
  await linkPlayerUser(admin, strongsvillePlayer.player_id, guardianTestId, 'guardian')
  const guardianTestPlayerUserId = await ensureUser(admin, usersByEmail, {
    email: slugEmail('seed.playerlogin.strongsville-mustangs.8u.aa.guardian-test'),
    password,
    accountKind: 'player',
    firstName: strongsvillePlayer.first_name,
    lastName: strongsvillePlayer.last_name
  })
  await linkPlayerUser(admin, strongsvillePlayer.player_id, guardianTestPlayerUserId, 'player')

  let tournamentIndex = 0
  for (const org of ORGANIZATIONS) {
    const dates = tournamentDates(tournamentIndex)
    const tournamentId = await upsertTournament(admin, hockey.id, staffIds[org.slug].manager, {
      name: `HockeyTime Tournaments ${org.tournament}`,
      city: org.tournamentCity,
      state: org.state,
      venue: org.venue,
      lat: org.tournamentLat,
      lng: org.tournamentLng,
      details: `${org.name} hosts this weekend event. Ages and levels on the ice include the teams this organization ices.`,
      ...dates
    })
    await upsertStaff(
      admin,
      'tournament_staff',
      { tournament_id: tournamentId, user_id: staffIds[org.slug].manager },
      { tournament_id: tournamentId, user_id: staffIds[org.slug].manager, role: 'director' }
    )
    if (org.slug === 'strongsville-mustangs') {
      await upsertStaff(
        admin,
        'tournament_staff',
        { tournament_id: tournamentId, user_id: managerTestId },
        { tournament_id: tournamentId, user_id: managerTestId, role: 'director' }
      )
    }
    tournamentIndex += 1
  }

  for (const event of DIRECTOR_TOURNAMENTS) {
    const dates = tournamentDates(tournamentIndex)
    const tournamentId = await upsertTournament(admin, hockey.id, directorId, {
      name: `HockeyTime Tournaments ${event.phrase}`,
      city: event.city,
      state: event.state,
      venue: event.venue,
      lat: event.lat,
      lng: event.lng,
      details: 'Independent HockeyTime weekend. Age and level notes are in this description because the app has no tournament series yet.',
      ...dates
    })
    await upsertStaff(
      admin,
      'tournament_staff',
      { tournament_id: tournamentId, user_id: directorId },
      { tournament_id: tournamentId, user_id: directorId, role: 'director' }
    )
    tournamentIndex += 1
  }

  const rankRefresh = await admin.rpc('refresh_all_team_follower_ranks')
  if (rankRefresh.error) {
    console.warn(`Follower rank refresh skipped: ${rankRefresh.error.message}`)
  }

  const sampleManagerEmail = slugEmail('seed.manager.strongsville-mustangs')
  const samplePlayerEmail = slugEmail('seed.playerlogin.strongsville-mustangs.8u.aa')
  const anon = createAnonClient()
  const { error: signInError } = await anon.auth.signInWithPassword({
    email: sampleManagerEmail,
    password
  })
  if (signInError) throw new Error(`Seed manager sign-in failed: ${signInError.message}`)
  await anon.auth.signOut()
  const { error: playerSignInError } = await anon.auth.signInWithPassword({
    email: samplePlayerEmail,
    password
  })
  if (playerSignInError) throw new Error(`Seed player sign-in failed: ${playerSignInError.message}`)

  const summary = {
    teams: await countRows(admin, 'teams'),
    tournaments: await countRows(admin, 'tournaments'),
    players: await countRows(admin, 'players'),
    roster: await countRows(admin, 'team_roster'),
    teamStaff: await countRows(admin, 'team_staff'),
    tournamentStaff: await countRows(admin, 'tournament_staff'),
    users: (await listAllUsers(admin)).length,
    playerLinks: await countRows(admin, 'player_users')
  }
  console.log('Seed complete', summary)
  console.log(`Sample seeded manager: ${sampleManagerEmail}`)
  console.log(`Sample seeded player: ${samplePlayerEmail}`)
  console.log('Seeded @example.com accounts share one password from SEED_ACCOUNT_PASSWORD or TEST_LOGIN_PASSWORD.')
}

main().catch(error => {
  console.error(error.message || error)
  process.exit(1)
})
