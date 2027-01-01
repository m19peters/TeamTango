export const MONEY_ERROR = 'Enter an amount in dollars, such as 25 or 25.00.'

export const parseMoney = (value, { allowBlank = false } = {}) => {
  if (value == null || String(value).trim() === '') {
    return allowBlank ? { value: null, error: null } : { value: null, error: MONEY_ERROR }
  }
  const raw = String(value).trim().replace(/^\$/, '')
  if (!/^\d+(\.\d{1,2})?$/.test(raw)) {
    return { value: null, error: MONEY_ERROR }
  }
  const amount = Number(raw)
  if (!Number.isFinite(amount) || amount < 0) {
    return { value: null, error: MONEY_ERROR }
  }
  return { value: Math.round(amount * 100) / 100, error: null }
}

export const parseInstallmentCount = (value) => {
  if (value == null || String(value).trim() === '') return { value: null, error: null }
  const raw = String(value).trim()
  if (!/^\d+$/.test(raw)) {
    return { value: null, error: 'Monthly payments must be a whole number, or blank for pay in full.' }
  }
  const count = Number(raw)
  if (count < 2 || count > 24) {
    return { value: null, error: 'Monthly payments must be from 2 to 24, or blank for pay in full.' }
  }
  return { value: count, error: null }
}
