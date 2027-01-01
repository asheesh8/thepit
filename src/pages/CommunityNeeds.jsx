import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import Avatar from '../components/Avatar'

const TITLE_MAX = 100
const DETAILS_MAX = 1000
const EMPTY_FORM = { title: '', details: '' }

const STATUSES = [
  { key: 'open', label: 'OPEN', color: 'var(--dim)' },
  { key: 'planned', label: 'PLANNED', color: 'var(--gold)' },
  { key: 'building', label: 'BUILDING', color: 'var(--red)' },
  { key: 'shipped', label: 'SHIPPED', color: 'var(--green)' },
  { key: 'declined', label: 'NOT NOW', color: 'var(--dim)' },
]

const TABS = [
  { key: 'active', label: 'ACTIVE', statuses: ['open', 'planned', 'building'], empty: 'NO REQUESTS YET' },
  { key: 'shipped', label: 'SHIPPED', statuses: ['shipped'], empty: 'NOTHING SHIPPED YET' },
  { key: 'declined', label: 'NOT NOW', statuses: ['declined'], empty: 'NOTHING HERE' },
]

// profiles is reachable from feature_requests two ways (author and voters),
// so the author's foreign key has to be named.
const REQUEST_FIELDS = 'id, user_id, title, details, status, created_at, profiles!feature_requests_user_id_fkey(username, avatar_url), feature_request_votes(user_id)'

const mono = { fontFamily: 'Space Mono', fontSize: '10px', letterSpacing: '0.08em' }

const inputStyle = {
  width: '100%',
  background: 'var(--black)',
  border: '1px solid var(--border)',
  padding: '12px 14px',
  color: 'var(--text)',
  fontSize: '16px',
}

const labelStyle = { ...mono, color: 'var(--dim)', display: 'block', marginBottom: '8px' }

const toRequest = ({ profiles, feature_request_votes: votes, ...row }) => ({
  ...row,
  author: profiles,
  voters: (votes || []).map(vote => vote.user_id),
})

// Most wanted first, newest first on a tie.
const byVotes = (a, b) => b.voters.length - a.voters.length || b.created_at.localeCompare(a.created_at)

export default function CommunityNeeds({ session }) {
  const userId = session.user.id
  const [requests, setRequests] = useState([])
  const [isAdmin, setIsAdmin] = useState(false)
  const [loading, setLoading] = useState(true)
  const [loadFailed, setLoadFailed] = useState(false)
  const [error, setError] = useState('')
  const [tab, setTab] = useState('active')
  const [form, setForm] = useState(EMPTY_FORM)
  const [showForm, setShowForm] = useState(false)
  const [saving, setSaving] = useState(false)
  const [busyId, setBusyId] = useState(null)
  const [confirmId, setConfirmId] = useState(null)

  useEffect(() => {
    let cancelled = false
    Promise.all([
      supabase.from('feature_requests').select(REQUEST_FIELDS),
      supabase.from('app_admins').select('user_id').eq('user_id', userId).maybeSingle(),
    ]).then(([requestResult, adminResult]) => {
      if (cancelled) return
      if (requestResult.error) setLoadFailed(true)
      else setRequests(requestResult.data.map(toRequest).sort(byVotes))
      setIsAdmin(Boolean(adminResult.data))
      setLoading(false)
    })
    return () => { cancelled = true }
  }, [userId])

  const patchRequest = (id, patch) => {
    setRequests(prev => prev.map(request => (request.id === id ? { ...request, ...patch } : request)))
  }

  const addRequest = async (event) => {
    event.preventDefault()
    const title = form.title.trim()
    if (!title) return
    setSaving(true)
    setError('')
    const { data, error: insertError } = await supabase
      .from('feature_requests')
      .insert({ user_id: userId, title, details: form.details.trim() })
      .select(REQUEST_FIELDS)
      .single()
    if (insertError) {
      setError("Your request didn't post. Try again.")
      setSaving(false)
      return
    }
    // Asking for something counts as your vote for it.
    const { error: voteError } = await supabase
      .from('feature_request_votes')
      .insert({ request_id: data.id, user_id: userId })
    const created = { ...toRequest(data), voters: voteError ? [] : [userId] }
    setRequests(prev => [...prev, created].sort(byVotes))
    setForm(EMPTY_FORM)
    setShowForm(false)
    setTab('active')
    setSaving(false)
  }

  // The list isn't re-sorted on a vote, so cards don't jump under your finger.
  const toggleVote = async (request) => {
    const voted = request.voters.includes(userId)
    setBusyId(request.id)
    setError('')
    const votes = supabase.from('feature_request_votes')
    const { error: voteError } = voted
      ? await votes.delete().eq('request_id', request.id).eq('user_id', userId)
      : await votes.insert({ request_id: request.id, user_id: userId })
    if (voteError) setError("Your vote didn't save. Try again.")
    else patchRequest(request.id, {
      voters: voted ? request.voters.filter(id => id !== userId) : [...request.voters, userId],
    })
    setBusyId(null)
  }

  const changeStatus = async (request, status) => {
    setBusyId(request.id)
    setError('')
    const { error: statusError } = await supabase.from('feature_requests').update({ status }).eq('id', request.id)
    if (statusError) setError("The status didn't change. Try again.")
    else patchRequest(request.id, { status })
    setBusyId(null)
  }

  const removeRequest = async (request) => {
    setBusyId(request.id)
    setError('')
    const { error: deleteError } = await supabase.from('feature_requests').delete().eq('id', request.id)
    if (deleteError) setError("The request wasn't deleted. Try again.")
    else setRequests(prev => prev.filter(item => item.id !== request.id))
    setConfirmId(null)
    setBusyId(null)
  }

  const inTab = ({ statuses }) => requests.filter(request => statuses.includes(request.status))
  const activeTab = TABS.find(item => item.key === tab)
  const visible = inTab(activeTab)

  return (
    <div style={{ paddingTop: 'calc(56px + env(safe-area-inset-top, 0px))', minHeight: '100vh' }}>
      <div className="page-shell" style={{ maxWidth: '760px', margin: '0 auto', padding: '32px 24px' }}>
        <div className="page-title-row" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-end', gap: '20px', marginBottom: '28px' }}>
          <div>
            <h1 style={{ fontSize: '3rem', lineHeight: 1, marginBottom: '4px' }}>COMMUNITY NEEDS</h1>
            <p style={{ ...mono, color: 'var(--dim)' }}>ASK FOR WHAT YOU NEED. VOTE FOR WHAT GETS BUILT.</p>
          </div>
          {!loading && !loadFailed && (
            <button onClick={() => setShowForm(prev => !prev)} aria-expanded={showForm} className="btn btn-red" style={{ padding: '12px 18px', fontSize: '11px', flexShrink: 0 }}>
              {showForm ? 'CLOSE' : '+ REQUEST'}
            </button>
          )}
        </div>

        {error && (
          <div role="alert" className="card" style={{ padding: '14px', marginBottom: '18px', color: 'var(--gold)', fontSize: '14px' }}>
            {error}
          </div>
        )}

        {showForm && (
          <form onSubmit={addRequest} className="card" style={{ padding: '22px', marginBottom: '24px', display: 'flex', flexDirection: 'column', gap: '18px' }}>
            <div>
              <label htmlFor="need-title" style={labelStyle}>WHAT DO YOU NEED? *</label>
              <input
                id="need-title"
                value={form.title}
                onChange={event => setForm({ ...form, title: event.target.value })}
                placeholder="Filter my journal by session"
                maxLength={TITLE_MAX}
                required
                autoFocus
                style={inputStyle}
              />
            </div>
            <div>
              <label htmlFor="need-details" style={labelStyle}>HOW WOULD IT HELP YOUR TRADING?</label>
              <textarea
                id="need-details"
                value={form.details}
                onChange={event => setForm({ ...form, details: event.target.value })}
                placeholder="I want to see if my New York trades are worse than London."
                maxLength={DETAILS_MAX}
                rows={4}
                style={{ ...inputStyle, resize: 'vertical', lineHeight: 1.6 }}
              />
            </div>
            <button type="submit" disabled={saving || !form.title.trim()} className="btn btn-red" style={{ justifyContent: 'center', padding: '15px' }}>
              {saving ? 'POSTING...' : 'POST REQUEST'}
            </button>
          </form>
        )}

        {loading ? (
          <p style={{ ...mono, textAlign: 'center', padding: '60px', color: 'var(--dim)' }}>LOADING REQUESTS...</p>
        ) : loadFailed ? (
          <p role="alert" style={{ textAlign: 'center', padding: '60px 20px', color: 'var(--dim)' }}>
            Requests didn't load. Refresh the page to try again.
          </p>
        ) : (
          <>
            <div style={{ display: 'flex', borderBottom: '1px solid var(--border)', marginBottom: '18px' }}>
              {TABS.map(item => (
                <button
                  key={item.key}
                  onClick={() => setTab(item.key)}
                  aria-pressed={tab === item.key}
                  style={{
                    ...mono, background: 'none', border: 'none', padding: '14px 14px 14px 0', marginRight: '10px', marginBottom: '-1px',
                    borderBottom: `2px solid ${tab === item.key ? 'var(--red)' : 'transparent'}`,
                    color: tab === item.key ? 'var(--text)' : 'var(--dim)',
                  }}
                >
                  {item.label} {inTab(item).length}
                </button>
              ))}
            </div>

            {visible.length === 0 ? (
              <div style={{ textAlign: 'center', padding: '60px 20px' }}>
                <div style={{ fontFamily: 'Bebas Neue', fontSize: '2.4rem', color: 'var(--dim)' }}>{activeTab.empty}</div>
                {tab === 'active' && <p style={{ color: 'var(--dim)', fontSize: '14px' }}>Be the first to ask for something.</p>}
              </div>
            ) : visible.map(request => (
              <RequestCard
                key={request.id}
                request={request}
                voted={request.voters.includes(userId)}
                canDelete={isAdmin || request.user_id === userId}
                isAdmin={isAdmin}
                busy={busyId === request.id}
                confirming={confirmId === request.id}
                onVote={() => toggleVote(request)}
                onStatus={status => changeStatus(request, status)}
                onAskDelete={() => setConfirmId(request.id)}
                onCancelDelete={() => setConfirmId(null)}
                onDelete={() => removeRequest(request)}
              />
            ))}
          </>
        )}
      </div>
    </div>
  )
}

function RequestCard({ request, voted, canDelete, isAdmin, busy, confirming, onVote, onStatus, onAskDelete, onCancelDelete, onDelete }) {
  const status = STATUSES.find(item => item.key === request.status)
  const votingOpen = !['shipped', 'declined'].includes(request.status)
  const count = request.voters.length
  const textButton = { ...mono, background: 'none', border: 'none', color: 'var(--dim)', padding: '10px 0' }

  return (
    <article className="card" style={{ display: 'flex', gap: '16px', padding: '16px', marginBottom: '12px' }}>
      <button
        onClick={onVote}
        disabled={busy || !votingOpen}
        aria-pressed={voted}
        aria-label={`Upvote ${request.title}, ${count} ${count === 1 ? 'vote' : 'votes'}`}
        style={{
          flexShrink: 0, alignSelf: 'flex-start', width: '48px', height: '56px',
          display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: '2px',
          background: voted ? 'var(--red)' : 'transparent',
          border: `1px solid ${voted ? 'var(--red)' : 'var(--border)'}`,
          color: voted ? '#fff' : 'var(--text)',
          cursor: votingOpen ? 'pointer' : 'default',
        }}
      >
        <span aria-hidden="true" style={{ fontSize: '11px', lineHeight: 1 }}>▲</span>
        <span style={{ fontFamily: 'Space Mono', fontSize: '15px', fontWeight: 700 }}>{count}</span>
      </button>

      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'flex-start', gap: '6px 12px' }}>
          <h3 style={{ fontFamily: 'DM Sans', fontSize: '16px', fontWeight: 500, letterSpacing: 0, lineHeight: 1.4, overflowWrap: 'anywhere' }}>{request.title}</h3>
          {isAdmin ? (
            <select
              value={request.status}
              onChange={event => onStatus(event.target.value)}
              disabled={busy}
              aria-label={`Status of ${request.title}`}
              style={{ ...mono, background: 'var(--black)', border: '1px solid var(--border)', color: 'var(--text)', padding: '8px' }}
            >
              {STATUSES.map(item => <option key={item.key} value={item.key}>{item.label}</option>)}
            </select>
          ) : (
            <span style={{ ...mono, color: status.color, paddingTop: '4px' }}>{status.label}</span>
          )}
        </div>

        {request.details && (
          <p style={{ fontSize: '14px', lineHeight: 1.6, color: 'var(--dim)', marginTop: '6px', whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>
            {request.details}
          </p>
        )}

        <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: '0 14px', minHeight: '36px', marginTop: '6px' }}>
          <Link to={`/profile/${request.author.username}`} style={{ ...mono, letterSpacing: 0, display: 'flex', alignItems: 'center', gap: '8px', color: 'var(--dim)' }}>
            <Avatar url={request.author.avatar_url} username={request.author.username} size={20} />
            @{request.author.username}
          </Link>
          <span style={{ ...mono, letterSpacing: 0, color: 'var(--dim)' }}>
            {new Date(request.created_at).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })}
          </span>
          {canDelete && (
            <span style={{ marginLeft: 'auto', display: 'flex', gap: '14px' }}>
              {confirming ? (
                <>
                  <button onClick={onDelete} disabled={busy} style={{ ...textButton, color: 'var(--red)' }}>DELETE FOR GOOD</button>
                  <button onClick={onCancelDelete} disabled={busy} style={textButton}>KEEP</button>
                </>
              ) : (
                <button onClick={onAskDelete} disabled={busy} aria-label={`Delete ${request.title}`} style={textButton}>DELETE</button>
              )}
            </span>
          )}
        </div>
      </div>
    </article>
  )
}
