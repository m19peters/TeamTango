export function authRedirectUrl(path = '/login') {
  const safePath = typeof path === 'string' && path.startsWith('/') ? path : '/login'
  return `${window.location.origin}${safePath}`
}

export function readAuthLinkError() {
  const rawHash = window.location.hash.startsWith('#') ? window.location.hash.slice(1) : window.location.hash
  const hashParams = new URLSearchParams(rawHash)
  const queryParams = new URLSearchParams(window.location.search)
  const description = hashParams.get('error_description') || queryParams.get('error_description') || ''
  const code = hashParams.get('error_code') || queryParams.get('error_code') || hashParams.get('error') || queryParams.get('error') || ''
  if (!description && !code) return ''
  return friendlyAuthError(description || code)
}

export function isPasswordRecoveryLink() {
  const rawHash = window.location.hash.startsWith('#') ? window.location.hash.slice(1) : window.location.hash
  const hashParams = new URLSearchParams(rawHash)
  const queryParams = new URLSearchParams(window.location.search)
  return hashParams.get('type') === 'recovery' || queryParams.get('mode') === 'reset' || queryParams.get('type') === 'recovery'
}

export function friendlyAuthError(rawMessage) {
  const message = String(rawMessage || '').trim()
  const lower = message.toLowerCase()

  if (!message) return 'Something went wrong. Please try again.'
  if (lower.includes('email not confirmed')) {
    return 'This email still needs to be confirmed. Open the newest TeamTango email, or resend one below.'
  }
  if (lower.includes('invalid login credentials')) {
    return 'That email or password did not match. Try again, or reset the password.'
  }
  if (lower.includes('user already registered') || lower.includes('already been registered')) {
    return 'An account already uses this email. Sign in, or reset the password if you do not remember it.'
  }
  if (lower.includes('rate limit') || lower.includes('over_email_send_rate_limit') || lower.includes('email rate limit')) {
    return 'TeamTango cannot send another email yet. Wait a little while, then try again. Use only the newest email if one already arrived.'
  }
  if (lower.includes('email address not authorized') || lower.includes('not authorized')) {
    return 'TeamTango could not send email to that address yet. The account owner needs to finish email setup, or confirm the account directly.'
  }
  if (lower.includes('is invalid') && lower.includes('email address')) {
    return 'That email address cannot receive a TeamTango confirmation email. Use an address that can receive mail.'
  }
  if (lower.includes('expired') || lower.includes('otp_expired') || lower.includes('invalid or has expired') || lower.includes('email link is invalid')) {
    return 'That email link is expired or already used. Request a new one, and open only the newest email.'
  }
  if (lower.includes('password should be at least')) {
    return 'Password must be at least 6 characters long.'
  }
  if (lower.includes('signup requires a valid password') || lower.includes('password is known to be weak')) {
    return 'Choose a stronger password and try again.'
  }
  return message
}

export function safeRedirectPath(rawPath, fallback = '/teams') {
  if (!rawPath || typeof rawPath !== 'string') return fallback
  let decoded = rawPath
  try {
    decoded = decodeURIComponent(rawPath)
  } catch (error) {
    return fallback
  }
  if (!decoded.startsWith('/') || decoded.startsWith('//') || decoded.startsWith('/login')) return fallback
  return decoded
}
