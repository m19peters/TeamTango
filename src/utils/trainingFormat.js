import { formatClockTime } from './clockTime.js'
import { formatFeedTime } from './feedTime.js'

export const formatTrainingTime = (value) => formatClockTime(value)

export const formatTrainingDate = (value) => {
  if (!value) return ''
  const match = String(value).match(/^(\d{4})-(\d{2})-(\d{2})/)
  if (!match) return String(value)
  const date = new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]))
  if (Number.isNaN(date.getTime())) return String(value)
  return date.toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })
}

export const formatTrainingClock = (value) => formatClockTime(value)

export const formatTrainingEventWhen = (event) => {
  return [formatTrainingDate(event?.event_date), formatTrainingClock(event?.event_time)].filter(Boolean).join(', ')
}

export const parsePaymentInstant = (value) => {
  if (!value) return null
  const raw = String(value).trim()
  if (!raw) return null
  const normalized = raw.includes('T') ? raw : raw.replace(' ', 'T')
  const hasZone = /(?:Z|[+-]\d{2}(?::?\d{2})?)$/i.test(normalized)
  const date = new Date(hasZone ? normalized : `${normalized}Z`)
  return Number.isNaN(date.getTime()) ? null : date
}

export const formatPaymentTime = (value) => {
  const date = parsePaymentInstant(value)
  if (!date) return value ? String(value) : ''
  return formatFeedTime(date)
}

export const eventAgeGroups = (event) => {
  if (Array.isArray(event?.age_groups) && event.age_groups.length) return event.age_groups
  return event?.age_group ? [event.age_group] : []
}

export const eventAgeLabel = (event) => eventAgeGroups(event).join(', ')

export const playerDisplayName = (player) => `${player?.first_name || ''} ${player?.last_name || ''}`.trim()

export const eventCountLabel = (event) => {
  const registered = Number(event?.registered_count) || 0
  const max = Number(event?.max_players) || 0
  return `${registered}/${max}`
}

export const eventIsFull = (event) => (Number(event?.registered_count) || 0) >= (Number(event?.max_players) || 0)

export const statusLabel = (status) => {
  if (status === 'waitlisted') return 'Wait list'
  if (status === 'registered') return 'Registered'
  if (status === 'cancelled') return 'Cancelled'
  return status || ''
}

export const costLabel = (cost) => {
  if (cost == null || cost === '') return 'Free'
  const amount = Number(cost)
  if (!Number.isFinite(amount) || amount <= 0) return 'Free'
  return `$${amount}`
}

export const paymentStatusLabel = (row) => {
  const cost = row?.event?.cost
  const paidEvent = (cost != null && Number(cost) > 0) || Number(row?.amount_cents) > 0
  if (!paidEvent) return ''
  if (row?.status === 'waitlisted') return ''
  if (row?.payment_status === 'paid') return 'Paid'
  if (row?.payment_status === 'refunded') return 'Refunded'
  return 'Unpaid'
}
