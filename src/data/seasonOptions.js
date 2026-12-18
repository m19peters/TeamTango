export const allowedSeasonYears = (existingYear = null) => {
  const currentYear = new Date().getFullYear()
  const years = [currentYear, currentYear + 1]
  const storedYear = Number(existingYear)
  if (existingYear != null && existingYear !== '' && Number.isInteger(storedYear) && storedYear >= 2000 && !years.includes(storedYear)) {
    years.unshift(storedYear)
  }
  return years
}

export const seasonLabel = (team) => {
  if (!team?.season) return ''
  if (!team.season_year || String(team.season) === String(team.season_year)) return String(team.season_year || team.season)
  return `${team.season} (${team.season_year})`
}
