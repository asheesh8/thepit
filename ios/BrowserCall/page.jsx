// The website's own calling code, on a page of its own, so the iPhone app can call a real browser.
import { useEffect, useRef, useState } from 'react'
import { createRoot } from 'react-dom/client'
import useWebRTCRoom from '../../src/hooks/useWebRTCRoom'

const { me, room } = Object.fromEntries(new URLSearchParams(location.search))
const peers = []
const Real = window.RTCPeerConnection
window.RTCPeerConnection = class extends Real { constructor(...all) { super(...all); peers.push(this) } }
// A moving drawing stands in for a shared screen.
navigator.mediaDevices.getDisplayMedia = async () => {
  const canvas = Object.assign(document.createElement('canvas'), { width: 640, height: 480 }), draw = canvas.getContext('2d')
  setInterval(() => { draw.fillStyle = `hsl(${Date.now() / 20 % 360} 80% 50%)`; draw.fillRect(0, 0, 640, 480) }, 50)
  return canvas.captureStream(20)
}
const post = (path, body) => fetch(`/${path}?me=${me}&room=${room}`, { method: 'POST', body: JSON.stringify(body) })

function Call() {
  const [participants, setParticipants] = useState([{ user_id: me }])
  const rtc = useWebRTCRoom({ userId: me, participants, sendSignal: (signal) => post('say', signal) })
  const now = useRef(rtc)
  useEffect(() => { now.current = rtc })
  useEffect(() => {
    let over = false, shared = false
    ;(async () => {
      await now.current.joinMedia()
      while (!over) {
        for (const signal of await (await fetch(`/hear?me=${me}&room=${room}`)).json()) {
          // On the site, this list is who the server says is in the room.
          if (signal.kind === 'peer-ready') setParticipants((all) => all.some((p) => p.user_id === signal.from) ? all : [...all, { user_id: signal.from }])
          if (signal.kind === 'peer-left') setParticipants((all) => all.filter((p) => p.user_id !== signal.from))
          await now.current.handleSignal(signal)
        }
      }
    })()
    const beat = setInterval(async () => {
      const seen = { joined: now.current.mediaState.joined, error: now.current.mediaState.error, streams: now.current.remoteStreams.length, states: peers.map((p) => p.connectionState), audio: 0, video: 0 }
      for (const peer of peers) for (const row of (await peer.getStats()).values()) if (row.type === 'inbound-rtp') { if (row.kind === 'audio') seen.audio += row.packetsReceived; else seen.video += row.framesDecoded ?? 0 }
      post('report', seen)
      if (!shared && seen.states.includes('connected')) { shared = true; setTimeout(() => now.current.shareScreen(), 1500) }
    }, 500)
    return () => { over = true; clearInterval(beat) }
  }, [])
  return null
}
createRoot(document.getElementById('root')).render(<Call />)
