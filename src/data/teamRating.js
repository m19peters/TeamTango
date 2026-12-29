// A team's self-assigned rating, stored on teams.rating for every sport.

export const TEAM_RATING_MIN = 50
export const TEAM_RATING_MAX = 100
export const TEAM_RATING_STEP = 0.1
export const TEAM_RATING_RANGE = `${TEAM_RATING_MIN} to ${TEAM_RATING_MAX}`
export const TEAM_RATING_ERROR = `Rating must be between ${TEAM_RATING_MIN} and ${TEAM_RATING_MAX}`
export const TEAM_RATING_REQUIRED = 'Rating is required'

const isBlank = (value) => value == null || String(value).trim() === ''

export function isValidTeamRating(raw) {
  if (isBlank(raw)) return true
  const value = Number(raw)
  return Number.isFinite(value) && value >= TEAM_RATING_MIN && value <= TEAM_RATING_MAX
}

export function normalizeTeamRating(raw) {
  if (isBlank(raw)) throw new Error(TEAM_RATING_REQUIRED)
  if (!isValidTeamRating(raw)) throw new Error(TEAM_RATING_ERROR)
  return Math.round(Number(raw) * 10) / 10
}

export function teamRatingLabel(rating) {
  return isBlank(rating) ? '' : `Rating ${Number(rating)}`
}
