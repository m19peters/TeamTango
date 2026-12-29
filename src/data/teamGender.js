// Team gender labels. Co-ed maps to boys for search, ranking, lookup, and matching.
// Single-gender sports set the gender. Age lists stay one per sport.

const SPORT_GENDER = {
  'Field Hockey': 'girls',
  Softball: 'girls',
  Football: 'boys',
  Baseball: 'boys'
}

export const TEAM_GENDERS = ['boys', 'girls', 'coed']
export const TOURNAMENT_GENDERS = ['girls', 'boys', 'mix']

export function sportGender(sportName) {
  return SPORT_GENDER[sportName] || null
}

export function sportSetsGender(sportName) {
  return Boolean(sportGender(sportName))
}

export function mappedGender(gender) {
  if (gender === 'girls') return 'girls'
  if (gender === 'boys' || gender === 'coed') return 'boys'
  return ''
}

export function genderLabel(gender) {
  if (gender === 'girls') return 'girls'
  if (gender === 'boys') return 'boys'
  if (gender === 'coed') return 'co-ed'
  if (gender === 'mix') return 'mix'
  return ''
}

export function storedGendersForMapped(mapped) {
  if (mapped === 'girls') return ['girls']
  if (mapped === 'boys') return ['boys', 'coed']
  return null
}

export function resolvedTeamGender(sportName, gender) {
  return sportGender(sportName) || gender || ''
}

export function genderChoicesForSport(sportName) {
  const fixed = sportGender(sportName)
  if (fixed) return [fixed]
  return TEAM_GENDERS
}

export function tournamentGenderChoices(sportName) {
  const fixed = sportGender(sportName)
  if (fixed === 'girls') return ['girls']
  if (fixed === 'boys') return ['boys', 'mix']
  return TOURNAMENT_GENDERS
}

export function defaultTournamentGender(sportName) {
  return sportGender(sportName) || ''
}

export function tournamentHidesTeamGender(tournamentGender, teamGender) {
  if (!tournamentGender || tournamentGender === 'mix') return false
  const mapped = mappedGender(teamGender)
  if (!mapped) return false
  return mapped !== tournamentGender
}

export function registrationGenderMismatch(tournamentGender, teamGender) {
  return tournamentHidesTeamGender(tournamentGender, teamGender)
}

export function discoverGenderForTeam(team) {
  return mappedGender(team?.gender)
}

export function discoverGenderForTournament(tournament) {
  if (tournament?.gender === 'girls' || tournament?.gender === 'boys') return tournament.gender
  return ''
}

export function genderLine(parts) {
  return parts.filter(Boolean)
}
