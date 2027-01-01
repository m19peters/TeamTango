const hasRecordedResult = (side) => Boolean(
  side && (side.outcome || side.team_score != null || side.opponent_score != null)
)

const outcomeFromScores = (teamScore, opponentScore) => {
  if (teamScore == null || opponentScore == null) return null
  if (teamScore > opponentScore) return 'win'
  if (teamScore < opponentScore) return 'loss'
  return 'tie'
}

const invertOutcome = (outcome) => {
  if (outcome === 'win') return 'loss'
  if (outcome === 'loss') return 'win'
  return outcome || null
}

const sideResult = (side, invert = false) => {
  if (!hasRecordedResult(side)) return null
  const teamScore = invert ? side.opponent_score : side.team_score
  const opponentScore = invert ? side.team_score : side.opponent_score
  const outcome = (invert ? invertOutcome(side.outcome) : side.outcome) || outcomeFromScores(teamScore, opponentScore)
  return { outcome, teamScore, opponentScore }
}

const resultsMatch = (left, right) => {
  if (!left || !right) return false
  return left.outcome === right.outcome
    && left.teamScore === right.teamScore
    && left.opponentScore === right.opponentScore
}

export const resolveRecentGameResult = (game, opponentSide, opponentListingStatus) => {
  const own = sideResult(game)
  const opponent = sideResult(opponentSide, true)
  const chosen = own || opponent
  if (!chosen) {
    return { outcome: null, teamScore: null, opponentScore: null, unofficial: false, disputed: false }
  }

  const bothRecorded = Boolean(own && opponent)
  const disputed = bothRecorded && !resultsMatch(own, opponent)
  const unofficial = !bothRecorded
    || !game?.game_id
    || !game?.opponent_team_id
    || opponentListingStatus !== 'official'
    || disputed

  return {
    outcome: chosen.outcome,
    teamScore: chosen.teamScore,
    opponentScore: chosen.opponentScore,
    unofficial: unofficial && !disputed,
    disputed
  }
}

export const recentGameResultLabel = (result) => {
  if (!result?.outcome && result?.teamScore == null && result?.opponentScore == null) {
    return 'No outcome yet'
  }
  const outcome = result.outcome || ''
  const score = result.teamScore != null && result.opponentScore != null
    ? `${result.teamScore}-${result.opponentScore}`
    : ''
  const text = [outcome, score].filter(Boolean).join(' ')
  if (result.disputed) return text ? `${text} · Disputed` : 'Disputed'
  if (result.unofficial) return text ? `Unofficial: ${text}` : 'Unofficial result'
  return text || 'No outcome yet'
}
