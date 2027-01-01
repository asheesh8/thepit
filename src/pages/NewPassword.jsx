import { useState } from 'react'
import { supabase } from '../lib/supabase'

const labelStyle = { fontFamily: 'Space Mono', fontSize: '9px', letterSpacing: '0.12em', color: 'var(--dim)', display: 'block', marginBottom: '8px' }
const inputStyle = { width: '100%', background: 'rgba(255,255,255,0.04)', border: '1px solid rgba(255,255,255,0.1)', padding: '13px 14px', color: 'var(--text)', fontSize: '16px', boxSizing: 'border-box' }

export default function NewPassword({ onDone }) {
  const [password, setPassword] = useState('')
  const [again, setAgain] = useState('')
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const submit = async (event) => {
    event.preventDefault()
    if (password !== again) { setError('The two passwords do not match.'); return }
    setSaving(true)
    setError('')
    const { error: saveError } = await supabase.auth.updateUser({ password })
    setSaving(false)
    if (saveError) { setError(saveError.message); return }
    onDone()
  }

  return (
    <main style={{ minHeight: '100vh', background: '#03040c', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: '24px' }}>
      <form onSubmit={submit} style={{ width: '100%', maxWidth: '400px', display: 'flex', flexDirection: 'column', gap: '20px' }}>
        <h1 style={{ fontSize: '2.8rem', lineHeight: 1 }}>SET A NEW PASSWORD</h1>
        <div>
          <label htmlFor="new-password" style={labelStyle}>NEW PASSWORD</label>
          <input id="new-password" type="password" autoComplete="new-password" required autoFocus
            value={password} onChange={event => setPassword(event.target.value)} style={inputStyle} />
        </div>
        <div>
          <label htmlFor="new-password-again" style={labelStyle}>TYPE IT AGAIN</label>
          <input id="new-password-again" type="password" autoComplete="new-password" required
            value={again} onChange={event => setAgain(event.target.value)} style={inputStyle} />
        </div>
        {error && <p role="alert" style={{ color: 'var(--red)', fontSize: '13px', lineHeight: 1.5 }}>{error}</p>}
        <button type="submit" disabled={saving} className="btn btn-red" style={{ padding: '14px', justifyContent: 'center' }}>
          {saving ? 'SAVING...' : 'SAVE PASSWORD'}
        </button>
        <button type="button" onClick={onDone} style={{ background: 'none', border: 'none', color: 'var(--dim)', fontSize: '13px', padding: '8px', cursor: 'pointer' }}>
          Keep my old password
        </button>
      </form>
    </main>
  )
}
