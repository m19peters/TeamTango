export function directionsUrl(location, userAgent = '') {
  const destination = String(location || '').trim()
  if (!destination) return ''

  const query = encodeURIComponent(destination)
  const agent = String(userAgent || '')
  const appleDevice = /iPhone|iPad|iPod/i.test(agent)
    || (/Macintosh/i.test(agent) && /Mobile/i.test(agent))

  if (appleDevice) {
    return `https://maps.apple.com/?daddr=${query}&dirflg=d`
  }

  return `https://www.google.com/maps/dir/?api=1&destination=${query}&travelmode=driving`
}
