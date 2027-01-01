import { Link } from 'react-router-dom'
import { lazy, Suspense } from 'react'
import LoadBoundary from './LoadBoundary'

// Only fetched when a profile shows it, so no other page pays for the 3D car.
const CarStage = lazy(() => import('./CarStage'))

export default function MotivationVault({ profile, stats, isOwn }) {
  const totalPnl = Number(stats?.totalPnl || 0)
  const pnlLabel = totalPnl >= 0 ? `+$${totalPnl.toFixed(0)}` : `-$${Math.abs(totalPnl).toFixed(0)}`
  const goalText = profile?.goal_text?.trim()

  // Don't render for other profiles if they haven't set a goal
  if (!goalText && !isOwn) return null

  return (
    <section className="motivation-vault" aria-label="Motivation vault">
      <div className="motivation-copy">
        <div className="motivation-kicker">WHY WE DO IT</div>

        {goalText ? (
          <>
            <h2 style={{ fontSize: '1.9rem', lineHeight: 1.1, marginBottom: '2px' }}>
              {goalText}
            </h2>
            <div className="motivation-stats">
              <span>{pnlLabel} PUBLIC P&L</span>
              <span>{stats?.backtestCount || 0} BACKTEST REPS</span>
            </div>
            {isOwn && (
              <Link to="/settings" className="btn motivation-link">EDIT GOAL</Link>
            )}
          </>
        ) : (
          <>
            <h2 style={{ fontSize: '1.6rem', lineHeight: 1.1, color: 'var(--dim)' }}>
              SET YOUR WHY
            </h2>
            <p style={{ color: 'var(--muted)', fontSize: '13px' }}>
              What are you building toward? Keep the dream visible every time you open your profile.
            </p>
            <Link to="/settings" className="btn btn-green motivation-link">ADD YOUR GOAL →</Link>
          </>
        )}
      </div>

      <div className="motivation-stage">
        <div className="motivation-pfp-coin">
          <div className="motivation-pfp" style={{ background: profile?.avatar_url ? `url(${profile.avatar_url}) center/cover` : 'var(--black)' }}>
            {!profile?.avatar_url && profile?.username?.slice(0, 1).toUpperCase()}
          </div>
          <span>SAVE THE WHY</span>
        </div>

        <div style={{ position: 'absolute', inset: 0, width: '100%', height: '100%' }}>
          <LoadBoundary>
            <Suspense fallback={null}>
              <CarStage />
            </Suspense>
          </LoadBoundary>
        </div>

      </div>
    </section>
  )
}
