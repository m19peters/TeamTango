export function leaveForCheckout(url) {
  if (!url) return false
  window.location.assign(url)
  return true
}
