// Stripe Connect countries a trainer can choose, with each country's default currency.
export const STRIPE_CONNECT_COUNTRIES = [
  { code: 'US', name: 'United States', currency: 'usd' },
  { code: 'CA', name: 'Canada', currency: 'cad' },
  { code: 'AU', name: 'Australia', currency: 'aud' },
  { code: 'AT', name: 'Austria', currency: 'eur' },
  { code: 'BE', name: 'Belgium', currency: 'eur' },
  { code: 'BG', name: 'Bulgaria', currency: 'eur' },
  { code: 'HR', name: 'Croatia', currency: 'eur' },
  { code: 'CY', name: 'Cyprus', currency: 'eur' },
  { code: 'CZ', name: 'Czech Republic', currency: 'czk' },
  { code: 'DK', name: 'Denmark', currency: 'dkk' },
  { code: 'EE', name: 'Estonia', currency: 'eur' },
  { code: 'FI', name: 'Finland', currency: 'eur' },
  { code: 'FR', name: 'France', currency: 'eur' },
  { code: 'DE', name: 'Germany', currency: 'eur' },
  { code: 'GR', name: 'Greece', currency: 'eur' },
  { code: 'HU', name: 'Hungary', currency: 'huf' },
  { code: 'IE', name: 'Ireland', currency: 'eur' },
  { code: 'IT', name: 'Italy', currency: 'eur' },
  { code: 'LV', name: 'Latvia', currency: 'eur' },
  { code: 'LI', name: 'Liechtenstein', currency: 'chf' },
  { code: 'LT', name: 'Lithuania', currency: 'eur' },
  { code: 'LU', name: 'Luxembourg', currency: 'eur' },
  { code: 'MT', name: 'Malta', currency: 'eur' },
  { code: 'NL', name: 'Netherlands', currency: 'eur' },
  { code: 'NZ', name: 'New Zealand', currency: 'nzd' },
  { code: 'NO', name: 'Norway', currency: 'nok' },
  { code: 'PL', name: 'Poland', currency: 'pln' },
  { code: 'PT', name: 'Portugal', currency: 'eur' },
  { code: 'RO', name: 'Romania', currency: 'ron' },
  { code: 'SG', name: 'Singapore', currency: 'sgd' },
  { code: 'SK', name: 'Slovakia', currency: 'eur' },
  { code: 'SI', name: 'Slovenia', currency: 'eur' },
  { code: 'ES', name: 'Spain', currency: 'eur' },
  { code: 'SE', name: 'Sweden', currency: 'sek' },
  { code: 'CH', name: 'Switzerland', currency: 'chf' },
  { code: 'GB', name: 'United Kingdom', currency: 'gbp' }
]

export const DEFAULT_STRIPE_CONNECT_COUNTRY = 'US'

const COUNTRY_BY_CODE = Object.fromEntries(
  STRIPE_CONNECT_COUNTRIES.map((country) => [country.code, country])
)

export function stripeConnectCountry(code) {
  const normalized = typeof code === 'string' ? code.trim().toUpperCase() : ''
  return COUNTRY_BY_CODE[normalized] || COUNTRY_BY_CODE[DEFAULT_STRIPE_CONNECT_COUNTRY]
}

export function stripeConnectCurrency(code) {
  return stripeConnectCountry(code).currency
}
