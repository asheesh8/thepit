import { useState } from 'react'
import { clearDeadLink, getDeadLink } from '../lib/passwordReset'

/** For someone already signed in who opens an emailed link that no longer works. */
export default function DeadLinkNotice() {
  const [show, setShow] = useState(() => !!getDeadLink())
  if (!show) return null

  const close = () => { clearDeadLink(); setShow(false) }

  return (
    <div role="alert" className="dead-link-notice">
      <p>That email link was already used or has expired. You are still signed in. For a new one, sign out and press FORGOT?</p>
      <button type="button" className="btn" onClick={close}>OK</button>
    </div>
  )
}
