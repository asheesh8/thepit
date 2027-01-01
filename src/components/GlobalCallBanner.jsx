import { useEffect, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { showDeviceNotification } from '../lib/deviceNotifications'
import useRingtone from '../hooks/useRingtone'

/**
 * Listens on the user's personal broadcast channel `user-calls-{userId}` and
 * shows a fullscreen-style ANSWER / DECLINE banner whenever an incoming call
 * arrives — even if the user is nowhere near /rooms.
 *
 * If the user is already inside the target room the Rooms.jsx inline banner
 * handles it, so this component stays silent (prevents double-banners).
 */
export default function GlobalCallBanner({ session }) {
  const [call, setCall] = useState(null)
  const dismissTimer = useRef(null)
  const navigate = useNavigate()
  const userId = session?.user?.id

  useRingtone(!!call, call ? `incoming:${call.roomId}` : 'incoming')

  useEffect(() => {
    if (!userId) return
    const ch = supabase
      .channel(`user-calls-${userId}`, { config: { private: true } })
      .on('broadcast', { event: 'call-invite' }, async ({ payload }) => {
        if (!payload?.roomId) return
        // The name comes from our own records, never from the invite itself.
        const { data: room } = await supabase
          .from('live_rooms')
          .select('host_id, dm_peer_id')
          .eq('id', payload.roomId)
          .eq('room_type', 'dm')
          .maybeSingle()
        const callerId = room?.host_id === userId ? room.dm_peer_id : room?.host_id
        if (!callerId) return
        const { data: caller } = await supabase
          .from('profiles').select('username').eq('id', callerId).maybeSingle()
        if (!caller) return
        const callerName = `@${caller.username}`
        // Use window.location (always current) to avoid stale closure
        if (window.location.pathname === `/rooms/${payload.roomId}`) return
        setCall({ roomId: payload.roomId, callerName })
        // Auto-dismiss after 30 s if unanswered
        clearTimeout(dismissTimer.current)
        dismissTimer.current = setTimeout(() => setCall(null), 30_000)
        showDeviceNotification({
          title: `${callerName} is calling`,
          body: 'Tap to answer',
          tag: `gcall-${payload.roomId}`,
          url: `/rooms/${payload.roomId}`,
          type: 'call',
          requireInteraction: true,
        })
      })
      .subscribe()
    return () => {
      clearTimeout(dismissTimer.current)
      supabase.removeChannel(ch)
    }
  }, [userId])

  if (!call) return null

  const answer = () => {
    clearTimeout(dismissTimer.current)
    setCall(null)
    navigate(`/rooms/${call.roomId}`, { state: { openId: call.roomId, autoJoinCall: true } })
  }

  const decline = () => {
    clearTimeout(dismissTimer.current)
    setCall(null)
  }

  return (
    <div className="incoming-call-banner">
      <div>
        <div className="incoming-call-kicker">INCOMING CALL</div>
        <div className="incoming-call-title">{call.callerName || 'Someone'} is calling</div>
        <div className="incoming-call-room">{call.title || 'Tap to join'}</div>
      </div>
      <div className="incoming-call-actions">
        <button className="btn" onClick={decline}>DECLINE</button>
        <button className="btn btn-green" onClick={answer}>ANSWER</button>
      </div>
    </div>
  )
}
