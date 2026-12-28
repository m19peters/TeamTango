const TOURNAMENT_LINK = /\[([^\]]+)\]\((\/tournaments\/[0-9a-fA-F-]{36}(?:\/(?:home|standings|calendar))?)\)/g

export const parseFeedBody = (body) => {
  const text = String(body || '')
  const parts = []
  let lastIndex = 0
  for (const match of text.matchAll(TOURNAMENT_LINK)) {
    if (match.index > lastIndex) {
      parts.push({ text: text.slice(lastIndex, match.index) })
    }
    parts.push({ text: match[1], to: match[2] })
    lastIndex = match.index + match[0].length
  }
  if (lastIndex < text.length) {
    parts.push({ text: text.slice(lastIndex) })
  }
  return parts.length ? parts : [{ text }]
}
