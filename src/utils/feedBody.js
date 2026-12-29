const TOURNAMENT_LINK = /\[([^\]]+)\]\((\/tournaments\/[0-9a-fA-F-]{36}(?:\/(?:home|standings|calendar))?)\)/g
const TEAM_TAG = /\{\{team:([0-9a-fA-F-]{36})\|([^}]*)\}\}/g
const BODY_TOKEN = new RegExp(`${TEAM_TAG.source}|${TOURNAMENT_LINK.source}`, 'g')

export const feedBodyPlain = (body) => {
  let text = String(body || '')
  let previous = ''
  while (text !== previous) {
    previous = text
    text = text.replace(TEAM_TAG, '$2')
  }
  return text
}

export const parseFeedBody = (body) => {
  const text = String(body || '')
  const parts = []
  let lastIndex = 0
  for (const match of text.matchAll(BODY_TOKEN)) {
    if (match.index > lastIndex) {
      parts.push({ text: text.slice(lastIndex, match.index) })
    }
    if (match[1]) {
      parts.push({ text: match[2], teamId: match[1] })
    } else {
      parts.push({ text: match[3], to: match[4] })
    }
    lastIndex = match.index + match[0].length
  }
  if (lastIndex < text.length) {
    parts.push({ text: text.slice(lastIndex) })
  }
  return parts.length ? parts : [{ text }]
}
