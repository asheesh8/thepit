/* eslint-disable react-hooks/immutability, react-hooks/exhaustive-deps */
import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import EntryCard from '../components/EntryCard'
import { Link } from 'react-router-dom'
import BadgeStrip from '../components/BadgeStrip'
import { deriveBadgeKeys, persistEarnedBadges } from '../lib/discipline'
import PinnedRulesPanel from '../components/PinnedRulesPanel'
import { attachProfiles } from '../lib/profiles'
import { fetchAll } from '../lib/fetchAll'
import { withReactionCounts } from '../lib/reactions'
import { removeUpload } from '../lib/uploads'

export default function Journal({ session }) {
  const [entries, setEntries] = useState([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [stats, setStats] = useState(null)
  const [badges, setBadges] = useState({ badgeKeys: [], currentStreak: 0 })

  useEffect(() => {
    loadEntries()
  }, [])

  const loadEntries = async () => {
    const { data, error: loadError } = await fetchAll(() => supabase
      .from('entries')
      .select('*, strategies(name), reactions(type, user_id)')
      .eq('user_id', session.user.id)
      .order('created_at', { ascending: false })
      .order('id'))
    if (loadError) {
      setError(`Could not load your journal: ${loadError.message}`)
      setLoading(false)
      return
    }

    const all = (await attachProfiles(data, 'id, username')).map(entry => withReactionCounts(entry, session.user.id))
    setEntries(all)

    const [{ data: strategies }, { data: reflections }, { data: badgeRows }] = await Promise.all([
      supabase.from('strategies').select('id').eq('user_id', session.user.id),
      fetchAll(() => supabase.from('backtest_reflections').select('*').eq('user_id', session.user.id).order('id')),
      supabase.from('user_badges').select('*').eq('user_id', session.user.id),
    ])

    // compute stats
    const trades = all.filter(e => e.pnl !== null)
    const wins = trades.filter(e => e.pnl > 0)
    const losses = trades.filter(e => e.pnl < 0)
    const totalPnl = trades.reduce((sum, e) => sum + e.pnl, 0)
    const avgMindset = all.length > 0 ? all.reduce((sum, e) => sum + (e.mindset_rating || 0), 0) / all.length : 0

    setStats({
      total: all.length,
      wins: wins.length,
      losses: losses.length,
      winRate: trades.length > 0 ? ((wins.length / trades.length) * 100).toFixed(0) : 0,
      totalPnl,
      avgMindset: avgMindset.toFixed(1),
    })

    const derived = deriveBadgeKeys({ entries: all, strategies: strategies || [], reflections: reflections || [] })
    await persistEarnedBadges(supabase, session.user.id, derived.badgeKeys, badgeRows || [])
    setBadges(derived)

    setLoading(false)
  }

  const deleteReflection = async (entry) => {
    if (!window.confirm('Delete the reflection text from this trade? The trade itself stays.')) return
    const { data } = await supabase
      .from('entries')
      .update({ reflection: '', what_id_do_differently: '' })
      .eq('id', entry.id)
      .eq('user_id', session.user.id)
      .select('*, strategies(name), reactions(type, user_id)')
      .single()
    if (data) {
      const [entryWithProfile] = await attachProfiles([data], 'id, username')
      setEntries(prev => prev.map(row => row.id === data.id ? withReactionCounts(entryWithProfile, session.user.id) : row))
    }
  }

  const deleteEntry = async (entry) => {
    if (!window.confirm('Delete this entire journal entry? This removes the trade card, chart, comments, and reactions.')) return
    setError('')
    // The picture goes first. If that fails the trade is still here to try again,
    // instead of a picture left online with nothing pointing to it.
    const { error: fileError } = await removeUpload(entry.chart_url)
    if (fileError) {
      setError('Could not delete the chart picture, so the trade was kept. Try again.')
      return
    }
    const { error: deleteError } = await supabase
      .from('entries')
      .delete()
      .eq('id', entry.id)
      .eq('user_id', session.user.id)
    if (deleteError) setError(deleteError.message)
    else loadEntries()
  }

  return (
    <div style={{ paddingTop: 'calc(56px + env(safe-area-inset-top, 0px))', minHeight: '100vh' }}>
      <div className="page-shell journal-shell" style={{ maxWidth: '680px', margin: '0 auto', padding: '32px 24px' }}>

        <div className="page-title-row" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-end', marginBottom: '32px' }}>
          <div>
            <h1 style={{ fontSize: '3rem', letterSpacing: '0.05em', lineHeight: 1, marginBottom: '4px' }}>MY JOURNAL</h1>
            <p style={{ fontFamily: 'Space Mono', fontSize: '10px', color: '#444440', letterSpacing: '0.1em' }}>
              PRIVATE. HONEST. YOURS.
            </p>
          </div>
          <Link to="/new" className="btn btn-red" style={{ padding: '10px 20px', fontSize: '11px' }}>+ LOG TRADE</Link>
        </div>

        {/* stats strip */}
        {stats && stats.total > 0 && (
          <div className="journal-stats-grid" style={{ display: 'grid', gridTemplateColumns: 'repeat(5, 1fr)', gap: '1px', background: '#242424', marginBottom: '32px' }}>
            {[
              { val: stats.total, label: 'TRADES' },
              { val: `${stats.winRate}%`, label: 'WIN RATE' },
              { val: stats.wins, label: 'WINS', color: '#2ec4b6' },
              { val: stats.losses, label: 'LOSSES', color: '#e63946' },
              { val: stats.totalPnl >= 0 ? `+$${stats.totalPnl.toFixed(0)}` : `-$${Math.abs(stats.totalPnl).toFixed(0)}`, label: 'TOTAL P&L', color: stats.totalPnl >= 0 ? '#2ec4b6' : '#e63946' },
            ].map(({ val, label, color }) => (
              <div key={label} style={{ background: '#111', padding: '16px', textAlign: 'center' }}>
                <div style={{ fontFamily: 'Bebas Neue', fontSize: '1.6rem', letterSpacing: '0.05em', color: color || '#e8e8e0' }}>{val}</div>
                <div style={{ fontFamily: 'Space Mono', fontSize: '8px', color: '#444440', letterSpacing: '0.1em', marginTop: '2px' }}>{label}</div>
              </div>
            ))}
          </div>
        )}

        <BadgeStrip badgeKeys={badges.badgeKeys} currentStreak={badges.currentStreak} />

        <PinnedRulesPanel session={session} context="journal" variant="strip" />

        {error && (
          <p role="alert" style={{ marginBottom: '20px', fontFamily: 'Space Mono', fontSize: '10px', color: 'var(--red)', lineHeight: 1.6 }}>{error}</p>
        )}

        {loading ? (
          <div style={{ textAlign: 'center', padding: '60px', fontFamily: 'Space Mono', fontSize: '11px', color: '#444440' }}>LOADING...</div>
        ) : entries.length === 0 && error ? null : entries.length === 0 ? (
          <div style={{ textAlign: 'center', padding: '60px' }}>
            <div style={{ fontFamily: 'Bebas Neue', fontSize: '3rem', color: '#2a2a2a', marginBottom: '12px' }}>START THE WORK</div>
            <p style={{ fontFamily: 'Space Mono', fontSize: '11px', color: '#444440', marginBottom: '24px' }}>YOUR FIRST TRADE ENTRY CHANGES EVERYTHING</p>
            <Link to="/new" className="btn btn-red">LOG YOUR FIRST TRADE</Link>
          </div>
        ) : (
          entries.map(entry => (
            <EntryCard
              key={entry.id}
              entry={entry}
              session={session}
              showActions={true}
              onDeleteReflection={deleteReflection}
              onDeleteEntry={deleteEntry}
            />
          ))
        )}
      </div>
    </div>
  )
}
