export const parseCalendarDate = (value) => {
  const match = String(value || '').match(/^(\d{4})-(\d{2})-(\d{2})/)
  if (!match) return null
  return new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]))
}

export const formatCalendarDate = (value, options = { month: 'short', day: 'numeric', year: 'numeric' }) => {
  const date = parseCalendarDate(value)
  if (!date) return value || ''
  return date.toLocaleDateString('en-US', options)
}
