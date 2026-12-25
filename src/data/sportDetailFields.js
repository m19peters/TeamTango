// Sport-specific team inputs. Add a field here when a sport needs another value.
// Values are stored on teams.sport_details under the field key.

export const SPORT_DETAIL_FIELDS = {
  Hockey: [
    {
      key: 'mhr',
      label: 'MHR',
      description: 'Approximate MyHockey rating, 50 to 100',
      type: 'number',
      min: 50,
      max: 100,
      step: 0.1
    }
  ]
}

export function getSportDetailFields(sportName) {
  return SPORT_DETAIL_FIELDS[sportName] || []
}

export function normalizeSportDetails(sportName, rawDetails) {
  const details = {}
  for (const field of getSportDetailFields(sportName)) {
    const raw = rawDetails?.[field.key]
    if (raw === '' || raw == null) continue

    if (field.type === 'number') {
      const value = Number(raw)
      if (!Number.isFinite(value) || value < field.min || value > field.max) {
        throw new Error(`${field.label} must be between ${field.min} and ${field.max}`)
      }
      details[field.key] = Math.round(value * 10) / 10
      continue
    }

    const text = String(raw).trim()
    if (text) details[field.key] = text
  }
  return details
}

export function sportDetailSummary(sportName, details) {
  return getSportDetailFields(sportName)
    .filter(field => details?.[field.key] != null && details[field.key] !== '')
    .map(field => `${field.label} ${details[field.key]}`)
}
