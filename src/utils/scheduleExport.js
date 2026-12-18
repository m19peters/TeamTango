const DEFAULT_DURATION_MINUTES = 60

const crcTable = (() => {
  const table = new Uint32Array(256)
  for (let i = 0; i < 256; i += 1) {
    let crc = i
    for (let bit = 0; bit < 8; bit += 1) {
      crc = (crc & 1) ? (0xedb88320 ^ (crc >>> 1)) : (crc >>> 1)
    }
    table[i] = crc >>> 0
  }
  return table
})()

function crc32(bytes) {
  let crc = 0xffffffff
  for (let i = 0; i < bytes.length; i += 1) {
    crc = crcTable[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8)
  }
  return (crc ^ 0xffffffff) >>> 0
}

function encodeUtf8(text) {
  return new TextEncoder().encode(text)
}

function concatBytes(parts) {
  const total = parts.reduce((sum, part) => sum + part.length, 0)
  const out = new Uint8Array(total)
  let offset = 0
  for (const part of parts) {
    out.set(part, offset)
    offset += part.length
  }
  return out
}

function u16(value) {
  const bytes = new Uint8Array(2)
  bytes[0] = value & 0xff
  bytes[1] = (value >>> 8) & 0xff
  return bytes
}

function u32(value) {
  const bytes = new Uint8Array(4)
  bytes[0] = value & 0xff
  bytes[1] = (value >>> 8) & 0xff
  bytes[2] = (value >>> 16) & 0xff
  bytes[3] = (value >>> 24) & 0xff
  return bytes
}

function zipStore(files) {
  const locals = []
  const centrals = []
  let offset = 0

  for (const file of files) {
    const nameBytes = encodeUtf8(file.name)
    const data = file.data
    const crc = crc32(data)
    const local = concatBytes([
      u32(0x04034b50),
      u16(20),
      u16(0),
      u16(0),
      u16(0),
      u16(0),
      u32(crc),
      u32(data.length),
      u32(data.length),
      u16(nameBytes.length),
      u16(0),
      nameBytes,
      data
    ])
    const central = concatBytes([
      u32(0x02014b50),
      u16(20),
      u16(20),
      u16(0),
      u16(0),
      u16(0),
      u16(0),
      u32(crc),
      u32(data.length),
      u32(data.length),
      u16(nameBytes.length),
      u16(0),
      u16(0),
      u16(0),
      u16(0),
      u32(0),
      u32(offset),
      nameBytes
    ])
    locals.push(local)
    centrals.push(central)
    offset += local.length
  }

  const centralDir = concatBytes(centrals)
  const end = concatBytes([
    u32(0x06054b50),
    u16(0),
    u16(0),
    u16(files.length),
    u16(files.length),
    u32(centralDir.length),
    u32(offset),
    u16(0)
  ])
  return concatBytes([...locals, centralDir, end])
}

function xmlEscape(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
}

function columnLetter(index) {
  let n = index + 1
  let letters = ''
  while (n > 0) {
    const rem = (n - 1) % 26
    letters = String.fromCharCode(65 + rem) + letters
    n = Math.floor((n - 1) / 26)
  }
  return letters
}

export function buildXlsx(headers, rows) {
  const sheetRows = [headers, ...rows].map((row, rowIndex) => {
    const cells = row.map((value, colIndex) => {
      const ref = `${columnLetter(colIndex)}${rowIndex + 1}`
      return `<c r="${ref}" t="inlineStr"><is><t xml:space="preserve">${xmlEscape(value)}</t></is></c>`
    }).join('')
    return `<row r="${rowIndex + 1}">${cells}</row>`
  }).join('')

  const files = [
    {
      name: '[Content_Types].xml',
      data: encodeUtf8(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
</Types>`)
    },
    {
      name: '_rels/.rels',
      data: encodeUtf8(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>`)
    },
    {
      name: 'xl/workbook.xml',
      data: encodeUtf8(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="Schedule" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>`)
    },
    {
      name: 'xl/_rels/workbook.xml.rels',
      data: encodeUtf8(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
</Relationships>`)
    },
    {
      name: 'xl/worksheets/sheet1.xml',
      data: encodeUtf8(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>${sheetRows}</sheetData>
</worksheet>`)
    }
  ]

  return zipStore(files)
}

function csvEscape(value) {
  const text = value == null ? '' : String(value)
  if (/[",\n\r]/.test(text)) return `"${text.replace(/"/g, '""')}"`
  return text
}

export function toCsv(headers, rows) {
  return [headers, ...rows].map((row) => row.map(csvEscape).join(',')).join('\r\n') + '\r\n'
}

function toTsv(headers, rows) {
  return [headers, ...rows].map((row) => row.map((value) => String(value ?? '').replace(/\t/g, ' ')).join('\t')).join('\n') + '\n'
}

function slugify(value) {
  return String(value || 'team')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '') || 'team'
}

function parseDate(isoDate) {
  const [year, month, day] = String(isoDate).split('-').map(Number)
  return { year, month, day }
}

function formatMdY(isoDate, padded = true) {
  const { year, month, day } = parseDate(isoDate)
  const mm = padded ? String(month).padStart(2, '0') : String(month)
  const dd = padded ? String(day).padStart(2, '0') : String(day)
  return `${mm}/${dd}/${year}`
}

function timeParts(time) {
  if (!time) return null
  const [hour, minute] = String(time).slice(0, 5).split(':').map(Number)
  if (!Number.isFinite(hour) || !Number.isFinite(minute)) return null
  return { hour, minute }
}

function formatAmPm(time) {
  const parts = timeParts(time)
  if (!parts) return ''
  const suffix = parts.hour >= 12 ? 'PM' : 'AM'
  const hour12 = parts.hour % 12 || 12
  return `${hour12}:${String(parts.minute).padStart(2, '0')} ${suffix}`
}

function formatMilitary(time) {
  if (!timeParts(time)) return ''
  return String(time).slice(0, 5)
}

function addMinutesToTime(time, minutes) {
  const parts = timeParts(time)
  if (!parts) return ''
  let total = parts.hour * 60 + parts.minute + minutes
  total = ((total % (24 * 60)) + (24 * 60)) % (24 * 60)
  const hour = Math.floor(total / 60)
  const minute = total % 60
  return `${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`
}

function durationMinutes(game) {
  const value = Number(game.duration_minutes)
  return Number.isInteger(value) && value > 0 ? value : DEFAULT_DURATION_MINUTES
}

function isAway(game) {
  return game.home_or_away === 'away'
}

function homeAwayLabel(game) {
  return isAway(game) ? 'Away' : 'Home'
}

function isGame(event) {
  return !event?.event_type || event.event_type === 'game'
}

function eventKind(event) {
  return event?.event_type === 'practice' || event?.event_type === 'other' ? event.event_type : 'game'
}

function eventTitle(team, event) {
  if (eventKind(event) === 'game') return `${team.name} vs ${event.opponent_name}`
  return event.title || (eventKind(event) === 'practice' ? 'Practice' : 'Event')
}

function gameTitle(team, game) {
  return eventTitle(team, game)
}

function onlyGames(events) {
  return (events || []).filter(isGame)
}

function locationOf(game, team) {
  return game.location || team.home_venue || ''
}

function icsEscape(value) {
  return String(value ?? '')
    .replace(/\\/g, '\\\\')
    .replace(/\n/g, '\\n')
    .replace(/,/g, '\\,')
    .replace(/;/g, '\\;')
}

function icsStamp(date = new Date()) {
  const pad = (n) => String(n).padStart(2, '0')
  return `${date.getUTCFullYear()}${pad(date.getUTCMonth() + 1)}${pad(date.getUTCDate())}T${pad(date.getUTCHours())}${pad(date.getUTCMinutes())}${pad(date.getUTCSeconds())}Z`
}

function icsLocal(isoDate, time) {
  const { year, month, day } = parseDate(isoDate)
  const parts = timeParts(time) || { hour: 0, minute: 0 }
  const pad = (n) => String(n).padStart(2, '0')
  return `${year}${pad(month)}${pad(day)}T${pad(parts.hour)}${pad(parts.minute)}00`
}

export function normalizeGames(games) {
  return [...(games || [])].sort((a, b) => {
    const dateCmp = String(a.date).localeCompare(String(b.date))
    if (dateCmp !== 0) return dateCmp
    return String(a.time || '').localeCompare(String(b.time || ''))
  })
}

export function exportWarnings(team, games) {
  const warnings = []
  const scheduledGames = onlyGames(games)
  const missingTime = games.filter((game) => !game.time).length
  const missingSide = scheduledGames.filter((game) => game.home_or_away !== 'home' && game.home_or_away !== 'away').length
  const missingDuration = games.filter((game) => !game.duration_minutes).length
  if (!games.length) warnings.push('This team has no scheduled events to export. Open dates are not included.')
  if (missingTime) warnings.push(`${missingTime} event${missingTime === 1 ? '' : 's'} ${missingTime === 1 ? 'has' : 'have'} no start time.`)
  if (missingSide) warnings.push(`${missingSide} game${missingSide === 1 ? '' : 's'} ${missingSide === 1 ? 'has' : 'have'} no home or away value. Export treats those games as home.`)
  if (missingDuration) warnings.push(`${missingDuration} event${missingDuration === 1 ? '' : 's'} ${missingDuration === 1 ? 'has' : 'have'} no duration. Export uses 60 minutes.`)
  if (!team?.name) warnings.push('Select a team before exporting.')
  return warnings
}

function fileBase(team, platform) {
  return `${slugify(team.name)}-${slugify(team.season)}-${platform}`
}

function sportsEngineSportManagement(team, games) {
  const headers = [
    'Start_Date', 'Start_Time', 'End_Date', 'End_Time', 'Title', 'Description', 'Location',
    'Location_URL', 'Location_Details', 'All_Day_Event', 'Event_Type', 'Tags', 'Team1_ID',
    'Team1_Division_ID', 'Team1_Is_Home', 'Team2_ID', 'Team2_Division_ID', 'Team2_Name',
    'Custom_Opponent', 'Event_ID', 'Game_ID', 'Affects_Standings', 'Points_Win', 'Points_Loss',
    'Points_Tie', 'Points_OT_Win', 'Points_OT_Loss', 'Division_Override'
  ]
  const rows = games.map((game) => {
    const duration = durationMinutes(game)
    const start = formatMilitary(game.time) || 'TBD'
    const end = game.time ? addMinutesToTime(game.time, duration) : ''
    const gameEvent = isGame(game)
    return [
      formatMdY(game.date),
      start,
      formatMdY(game.date),
      end,
      gameTitle(team, game),
      game.notes || '',
      locationOf(game, team),
      '',
      '',
      '0',
      gameEvent ? 'Game' : (eventKind(game) === 'practice' ? 'Practice' : 'Event'),
      '',
      '',
      '',
      gameEvent ? (isAway(game) ? '0' : '1') : '',
      '',
      '',
      gameEvent ? game.opponent_name : '',
      gameEvent ? '1' : '0',
      '',
      String(game.id || '').replace(/-/g, '').slice(0, 12),
      '',
      '',
      '',
      '',
      '',
      '',
      ''
    ]
  })
  return { headers, rows }
}

function sportsEngineSeasonManagement(team, games) {
  const headers = [
    'Event Type', 'Date', 'Start Time', 'End Time', 'Home Team', 'Away Team',
    'Venue / Sub-Venue', 'Status', 'Duration (Minutes)', 'Teams'
  ]
  const rows = games.map((game) => {
    const duration = durationMinutes(game)
    const start = formatAmPm(game.time)
    const end = game.time ? formatAmPm(addMinutesToTime(game.time, duration)) : ''
    if (!isGame(game)) {
      return [
        'Event',
        formatMdY(game.date),
        start,
        end,
        eventTitle(team, game),
        '',
        locationOf(game, team),
        'Scheduled',
        String(duration),
        team.name
      ]
    }
    const homeTeam = isAway(game) ? `Outside Opponent > ${game.opponent_name}` : team.name
    const awayTeam = isAway(game) ? team.name : `Outside Opponent > ${game.opponent_name}`
    return [
      'Game',
      formatMdY(game.date),
      start,
      end,
      homeTeam,
      awayTeam,
      locationOf(game, team),
      'Scheduled',
      String(duration),
      team.name
    ]
  })
  return { headers, rows }
}

function teamSnapClassic(team, games) {
  const headers = [
    'Date', 'Time', 'Duration (HH:MM)', 'Arrival Time (Minutes)', 'Name', 'Opponent Name',
    'Opponent Contact Name', 'Opponent Contact Phone Number', 'Opponent Contact E-mail Address',
    'Location Name', 'Location Address', 'Location Details', 'Location URL', 'Home or Away',
    'Uniform', 'Extra Label', 'Notes'
  ]
  const rows = games.map((game) => {
    const duration = durationMinutes(game)
    const hours = Math.floor(duration / 60)
    const minutes = duration % 60
    const gameEvent = isGame(game)
    return [
      formatMdY(game.date),
      formatAmPm(game.time),
      `${hours}:${String(minutes).padStart(2, '0')}`,
      '',
      gameEvent ? '' : eventTitle(team, game),
      gameEvent ? game.opponent_name : '',
      '',
      '',
      '',
      locationOf(game, team),
      team.venue_address && gameEvent && !isAway(game) ? team.venue_address : '',
      '',
      '',
      gameEvent ? (isAway(game) ? 'a' : 'h') : '',
      '',
      '',
      game.notes || ''
    ]
  })
  return { headers, rows }
}

function gameChangerCsv(team, games) {
  const headers = ['date', 'time', 'home', 'away', 'location', 'duration']
  const rows = onlyGames(games).map((game) => [
    formatMdY(game.date),
    formatAmPm(game.time),
    isAway(game) ? game.opponent_name : team.name,
    isAway(game) ? team.name : game.opponent_name,
    locationOf(game, team),
    String(durationMinutes(game))
  ])
  return { headers, rows }
}

function benchAppTeamCsv(team, games) {
  const headers = [
    'Type', 'Game Type', 'Title', 'Away', 'Home', 'Date', 'Time', 'Duration', 'Location', 'Address', 'Notes'
  ]
  const rows = games.map((game) => {
    const gameEvent = isGame(game)
    return [
      gameEvent ? 'GAME' : (eventKind(game) === 'practice' ? 'PRACTICE' : 'EVENT'),
      gameEvent ? 'REGULAR' : '',
      gameEvent ? '' : eventTitle(team, game),
      gameEvent ? (isAway(game) ? team.name : game.opponent_name) : '',
      gameEvent ? (isAway(game) ? game.opponent_name : team.name) : team.name,
      game.date,
      formatAmPm(game.time),
      String(durationMinutes(game)),
      locationOf(game, team),
      team.venue_address && (!gameEvent || !isAway(game)) ? team.venue_address : '',
      game.notes || ''
    ]
  })
  return { headers, rows }
}

function crossbarTeamSheet(team, games) {
  const headers = [
    'Event Type', 'Date', 'Start Time', 'End Time', 'Duration', 'Location', 'Street Address',
    'City', 'State/Province', 'Zip/Postal', 'Title', 'Home/Away', 'Opponent', 'Notes'
  ]
  const rows = games.map((game) => {
    const duration = durationMinutes(game)
    const end = game.time ? formatAmPm(addMinutesToTime(game.time, duration)) : ''
    const gameEvent = isGame(game)
    return [
      gameEvent ? 'Game' : (eventKind(game) === 'practice' ? 'Practice' : 'Other'),
      formatMdY(game.date, false),
      formatAmPm(game.time),
      end,
      String(duration),
      locationOf(game, team),
      (gameEvent ? !isAway(game) : true) ? (team.venue_address || '') : '',
      (gameEvent ? !isAway(game) : true) ? (team.city || '') : '',
      (gameEvent ? !isAway(game) : true) ? (team.state || '') : '',
      (gameEvent ? !isAway(game) : true) ? (team.zip || '') : '',
      gameEvent ? '' : eventTitle(team, game),
      gameEvent ? homeAwayLabel(game) : '',
      gameEvent ? game.opponent_name : '',
      game.notes || ''
    ]
  })
  return { headers, rows }
}

function crossbarClubSheet(team, games) {
  const headers = [
    'Facility', 'Rink', 'Date', 'Start Time', 'End Time', 'Duration', 'Team1', 'Opponent'
  ]
  const rows = onlyGames(games).filter((game) => !isAway(game)).map((game) => {
    const duration = durationMinutes(game)
    const end = game.time ? formatAmPm(addMinutesToTime(game.time, duration)) : ''
    return [
      locationOf(game, team),
      '',
      formatMdY(game.date),
      formatAmPm(game.time),
      end,
      String(duration),
      '',
      game.opponent_name
    ]
  })
  return { headers, rows }
}

function spondPasteRows(team, games) {
  const headers = [
    'Start date', 'Start time', 'Attendance time', 'End date', 'End time', 'Title', 'Description', 'Location'
  ]
  const rows = games.map((game) => {
    const duration = durationMinutes(game)
    return [
      game.date,
      formatMilitary(game.time),
      '',
      game.date,
      game.time ? addMinutesToTime(game.time, duration) : '',
      eventTitle(team, game),
      game.notes || '',
      locationOf(game, team)
    ]
  })
  return { headers, rows }
}

export function buildIcs(team, games) {
  const stamp = icsStamp()
  const events = games.map((game) => {
    const duration = durationMinutes(game)
    const startTime = game.time || '00:00:00'
    const endTime = game.time ? `${addMinutesToTime(game.time, duration)}:00` : '01:00:00'
    const lines = [
      'BEGIN:VEVENT',
      `UID:${game.id || `${team.id}-${game.date}-${eventTitle(team, game)}`}@teamtango`,
      `DTSTAMP:${stamp}`,
      `DTSTART:${icsLocal(game.date, startTime)}`,
      `DTEND:${icsLocal(game.date, endTime)}`,
      `SUMMARY:${icsEscape(eventTitle(team, game))}`,
      `LOCATION:${icsEscape(locationOf(game, team))}`,
      `DESCRIPTION:${icsEscape([isGame(game) ? homeAwayLabel(game) : '', game.notes].filter(Boolean).join(' · '))}`,
      'END:VEVENT'
    ]
    return lines.join('\r\n')
  })

  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//TeamTango//Schedule Handoff//EN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    ...events,
    'END:VCALENDAR',
    ''
  ].join('\r\n')
}

export function hejaManualList(team, games) {
  if (!games.length) return 'No scheduled events.'
  return games.map((game, index) => {
    const time = formatAmPm(game.time) || 'time not set'
    if (!isGame(game)) {
      return `${index + 1}. ${formatMdY(game.date)} ${time} · ${eventTitle(team, game)} · ${locationOf(game, team) || 'location not set'}`
    }
    return `${index + 1}. ${formatMdY(game.date)} ${time} · ${homeAwayLabel(game)} vs ${game.opponent_name} · ${locationOf(game, team) || 'location not set'}`
  }).join('\n')
}

export const PLATFORM_EXPORTS = [
  {
    id: 'crossbar',
    name: 'Crossbar',
    path: 'Team staff upload an .xls or .xlsx file on the team Schedule page. Club schedulers upload a facility spreadsheet. League iCal URLs are accepted only from named league products.',
    notes: [
      'The team upload columns come from the Crossbar team schedule upload preview.',
      'The team file includes games, practices, and other events. The club facility file includes home games only.',
      'TeamTango does not publish a league iCal URL, and Crossbar does not document accepting an arbitrary calendar feed.',
      'Club scheduler Team1 needs a Crossbar upload code. Leave it blank and assign the team in Crossbar if you do not have the code.'
    ],
    files: [
      { id: 'crossbar-team-xlsx', label: 'Download team schedule .xlsx', kind: 'xlsx' },
      { id: 'crossbar-club-xlsx', label: 'Download club facility .xlsx', kind: 'xlsx' }
    ]
  },
  {
    id: 'sportsengine',
    name: 'SportsEngine',
    path: 'Organization staff upload a CSV. Sport Management and Season Management use different columns and time formats. TeamTango does not call the SportsEngine API.',
    notes: [
      'Sport Management games need a SportsEngine Team1_ID. Fill that ID after download.',
      'Season Management expects Division Name > Team Name. TeamTango does not store a SportsEngine division, so the file uses the team name and Outside Opponent > opponent.',
      'These CSVs stay game files. Practices and other events are left out because the documented game columns require opponent teams.',
      'Use the file that matches the organization type. The two time formats are not interchangeable.'
    ],
    files: [
      { id: 'sportsengine-sport-csv', label: 'Download Sport Management CSV', kind: 'csv' },
      { id: 'sportsengine-season-csv', label: 'Download Season Management CSV', kind: 'csv' }
    ]
  },
  {
    id: 'teamsnap',
    name: 'TeamSnap',
    path: 'Classic TeamSnap team admins import a CSV from Schedule, Import, Schedule from File. TeamSnap ONE does not document a file import.',
    notes: [
      'This file uses the Classic team template columns, without the first column the template says to delete.',
      'A row with no opponent is treated as a practice. Other events use the Name column and leave Opponent Name blank.',
      'Team and organization templates are not interchangeable. This is the team file.',
      'If the team is on TeamSnap ONE, add events in that product. No ONE import file is documented.'
    ],
    files: [
      { id: 'teamsnap-classic-csv', label: 'Download Classic TeamSnap CSV', kind: 'csv' }
    ]
  },
  {
    id: 'gamechanger',
    name: 'GameChanger',
    path: 'An organization admin uploads a CSV of head-to-head games. Coaches cannot run this import. Teams in the file must already belong to the organization.',
    notes: [
      'Columns are date, time, home, away, location, duration.',
      'The import creates head-to-head games. It is not a practice or team-event import. Practices and other events are left out of this file.',
      'Team names must match the GameChanger organization. TBD opponents need a placeholder team named TBD.'
    ],
    files: [
      { id: 'gamechanger-csv', label: 'Download organization games CSV', kind: 'csv' }
    ]
  },
  {
    id: 'spond',
    name: 'Spond',
    path: 'In the web Season Planner, admins paste spreadsheet rows or import a one-time .ics file. Spond does not publish a named CSV specification and has no open API.',
    notes: [
      'Download the .ics file, or copy the paste rows into the Season Planner spreadsheet.',
      'The .ics import is one-time. Later TeamTango changes do not sync into Spond.',
      'Spond availability requests are a Spond event type. This handoff does not import player responses or TeamTango open dates.'
    ],
    files: [
      { id: 'spond-ics', label: 'Download one-time .ics', kind: 'ics' },
      { id: 'spond-paste', label: 'Copy Season Planner paste rows', kind: 'copy' }
    ]
  },
  {
    id: 'heja',
    name: 'Heja',
    path: 'Heja documents adding events by hand. It does not document a file import, an inbound calendar, or a public API.',
    notes: [
      'Use the list below to add each game, practice, or other event in Heja with title, date, time, location, and opponent when it is a game.',
      'Heja publishes an outbound calendar link. That link exports a Heja schedule. It does not import one.'
    ],
    files: [
      { id: 'heja-copy', label: 'Copy games for manual entry', kind: 'copy' }
    ]
  },
  {
    id: 'benchapp',
    name: 'BenchApp',
    path: 'Managers import CSV, Excel, or ICS from Schedule, Add, Import Schedule. BenchApp also accepts an inbound iCal, ICS, or WebCal URL.',
    notes: [
      'The team spreadsheet uses the league columns without Division, because BenchApp says the team template differs only by that column.',
      'Type uses GAME, PRACTICE, or EVENT. Columns are read by position. Dates use YYYY-MM-DD.',
      'TeamTango does not host a live BenchApp sync URL. Download the ICS file for a one-time import. Ongoing calendar sync is a BenchApp PRO feature on their side.'
    ],
    files: [
      { id: 'benchapp-csv', label: 'Download team CSV', kind: 'csv' },
      { id: 'benchapp-xlsx', label: 'Download team Excel .xlsx', kind: 'xlsx' },
      { id: 'benchapp-ics', label: 'Download ICS', kind: 'ics' }
    ]
  }
]

export function buildExport(fileId, team, games) {
  const ordered = normalizeGames(games)
  const gameOnly = onlyGames(ordered)
  const base = fileBase(team, fileId)

  if (fileId === 'crossbar-team-xlsx') {
    const sheet = crossbarTeamSheet(team, ordered)
    return {
      filename: `${base}.xlsx`,
      mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      bytes: buildXlsx(sheet.headers, sheet.rows)
    }
  }

  if (fileId === 'crossbar-club-xlsx') {
    const sheet = crossbarClubSheet(team, ordered)
    return {
      filename: `${base}.xlsx`,
      mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      bytes: buildXlsx(sheet.headers, sheet.rows)
    }
  }

  if (fileId === 'sportsengine-sport-csv') {
    const sheet = sportsEngineSportManagement(team, gameOnly)
    return { filename: `${base}.csv`, mime: 'text/csv;charset=utf-8', text: toCsv(sheet.headers, sheet.rows) }
  }

  if (fileId === 'sportsengine-season-csv') {
    const sheet = sportsEngineSeasonManagement(team, gameOnly)
    return { filename: `${base}.csv`, mime: 'text/csv;charset=utf-8', text: toCsv(sheet.headers, sheet.rows) }
  }

  if (fileId === 'teamsnap-classic-csv') {
    const sheet = teamSnapClassic(team, ordered)
    return { filename: `${base}.csv`, mime: 'text/csv;charset=utf-8', text: toCsv(sheet.headers, sheet.rows) }
  }

  if (fileId === 'gamechanger-csv') {
    const sheet = gameChangerCsv(team, ordered)
    return { filename: `${base}.csv`, mime: 'text/csv;charset=utf-8', text: toCsv(sheet.headers, sheet.rows) }
  }

  if (fileId === 'benchapp-csv') {
    const sheet = benchAppTeamCsv(team, ordered)
    return { filename: `${base}.csv`, mime: 'text/csv;charset=utf-8', text: toCsv(sheet.headers, sheet.rows) }
  }

  if (fileId === 'benchapp-xlsx') {
    const sheet = benchAppTeamCsv(team, ordered)
    return {
      filename: `${base}.xlsx`,
      mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      bytes: buildXlsx(sheet.headers, sheet.rows)
    }
  }

  if (fileId === 'spond-ics' || fileId === 'benchapp-ics') {
    return { filename: `${base}.ics`, mime: 'text/calendar;charset=utf-8', text: buildIcs(team, ordered) }
  }

  if (fileId === 'spond-paste') {
    const sheet = spondPasteRows(team, ordered)
    return { filename: `${base}.txt`, mime: 'text/plain;charset=utf-8', text: toTsv(sheet.headers, sheet.rows), copy: true }
  }

  if (fileId === 'heja-copy') {
    return { filename: `${base}.txt`, mime: 'text/plain;charset=utf-8', text: hejaManualList(team, ordered), copy: true }
  }

  throw new Error(`Unknown export ${fileId}`)
}

export function downloadExport(file) {
  const blob = file.bytes
    ? new Blob([file.bytes], { type: file.mime })
    : new Blob([file.text], { type: file.mime })
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = file.filename
  document.body.appendChild(link)
  link.click()
  link.remove()
  URL.revokeObjectURL(url)
}
