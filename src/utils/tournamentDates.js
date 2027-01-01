import { formatCalendarDate } from './calendarDate.js'
import { formatClockTime } from './clockTime.js'

export const formatTournamentDate = (value) => formatCalendarDate(value)

export const formatTournamentDateRange = (start, end) => {
  if (!start && !end) return ''
  if (!end || start === end) return formatTournamentDate(start || end)
  return `${formatTournamentDate(start)} to ${formatTournamentDate(end)}`
}

export const formatTournamentWhen = (date, time) => {
  return [formatTournamentDate(date), time ? formatClockTime(time) : ''].filter(Boolean).join(' ')
}
