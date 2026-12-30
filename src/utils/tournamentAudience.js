import { getSportAgeGroups } from '../data/sportOptions.js'

export const registrationTeamLabel = (row) => {
  const division = (row.tournament_divisions?.division_name || '').trim()
  return [row.age_group, division].filter(Boolean).join(' · ')
}

export const compareAges = (sportName) => {
  const ages = getSportAgeGroups(sportName)
  return (left, right) => {
    const a = ages.indexOf(left)
    const b = ages.indexOf(right)
    if (a !== -1 && b !== -1) return a - b
    if (a !== -1) return -1
    if (b !== -1) return 1
    return String(left).localeCompare(String(right), undefined, { numeric: true })
  }
}

const byName = (left, right) => (left.teams?.name || '').localeCompare(right.teams?.name || '')

// Groups registrations by their registered age group, then by division.
export const groupRegistrations = (registrations, divisions, sportName = '') => {
  const ages = new Map()
  for (const row of registrations) {
    if (!ages.has(row.age_group)) ages.set(row.age_group, [])
    ages.get(row.age_group).push(row)
  }
  return [...ages.keys()].sort(compareAges(sportName)).map(age => {
    const teams = ages.get(age).slice().sort(byName)
    const ageDivisions = divisions
      .filter(division => division.age_group === age)
      .sort((a, b) => (a.division_name || '').localeCompare(b.division_name || ''))
    const children = ageDivisions
      .map(division => ({
        key: `division:${division.id}`,
        label: division.division_name,
        teams: teams.filter(row => row.division_id === division.id)
      }))
      .filter(child => child.teams.length)
    if (ageDivisions.length) {
      const known = new Set(ageDivisions.map(division => division.id))
      const unassigned = teams.filter(row => !known.has(row.division_id))
      if (unassigned.length) children.push({ key: `unassigned:${age}`, label: 'Not assigned', teams: unassigned })
    }
    return { key: `age:${age}`, label: age, teams, children }
  })
}
