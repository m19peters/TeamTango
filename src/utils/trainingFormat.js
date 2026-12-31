export const formatTrainingTime = (value) => (value ? String(value).slice(0, 5) : '')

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
  if (row?.payment_status === 'paid') return 'Paid'
  if (row?.payment_status === 'refunded') return 'Refunded'
  return 'Unpaid'
}
