export const formatClockTime = (value) => {
  if (value == null || value === '') return ''
  const raw = String(value).trim()
  if (!raw || raw === 'All day' || raw === 'All Day' || raw === 'No time specified') return raw
  const match = raw.match(/^(\d{1,2}):(\d{2})(?::\d{2})?/)
  if (!match) return raw
  const hour = Number(match[1])
  const minute = Number(match[2])
  if (!Number.isFinite(hour) || !Number.isFinite(minute) || hour > 23 || minute > 59) return raw
  return new Date(2000, 0, 1, hour, minute).toLocaleTimeString('en-US', {
    hour: 'numeric',
    minute: '2-digit'
  })
}
