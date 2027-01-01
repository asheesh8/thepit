// Remembers that this tab was opened from a password reset link, so the
// new password screen shows even if the page is reloaded before it is saved.
const KEY = 'pit-password-reset'

// Set when an emailed link was already used or has expired: 'reset' or 'other'.
let deadLink = null

// Reset links land on /settings#...&type=recovery. This has to run before the
// Supabase client starts, because the client clears the address.
export function notePasswordReset() {
  const params = new URLSearchParams(window.location.hash.slice(1))
  if (params.get('type') === 'recovery' && params.has('access_token')) {
    sessionStorage.setItem(KEY, 'true')
  }
  if (params.has('error_code') || params.has('error_description')) {
    deadLink = window.location.pathname === '/settings' ? 'reset' : 'other'
    window.history.replaceState(null, '', window.location.pathname)
  }
}

export const isPasswordReset = () => sessionStorage.getItem(KEY) === 'true'

export const clearPasswordReset = () => sessionStorage.removeItem(KEY)

export const getDeadLink = () => deadLink

export const clearDeadLink = () => { deadLink = null }
