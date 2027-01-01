// Passes call signals between a browser page and the iPhone simulator on the same machine. Only for tests.
// node relay.mjs page.js
import { createServer } from 'node:http'
import { readFileSync } from 'node:fs'

const script = readFileSync(process.argv[2])
const waiting = new Map(), listening = new Map(), reports = new Map(), heard = new Map()
const key = (room, me) => `${room}/${me}`
const body = async (req) => { let text = ''; for await (const part of req) text += part; return JSON.parse(text) }

function pass(room, to) {
  const k = key(room, to), answer = listening.get(k), all = waiting.get(k) ?? []
  if (!answer || !all.length) return
  listening.delete(k); waiting.set(k, [])
  answer.end(JSON.stringify(all))
}

createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x'), me = url.searchParams.get('me'), room = url.searchParams.get('room')
  if (url.pathname === '/page.js') return res.setHeader('Content-Type', 'text/javascript').end(script)
  if (url.pathname === '/hear') {
    // Whoever listens is in the room from now on.
    heard.set(room, (heard.get(room) ?? new Set()).add(me))
    const k = key(room, me)
    listening.get(k)?.end('[]')
    listening.set(k, res)
    const end = setTimeout(() => { if (listening.get(k) === res) { listening.delete(k); res.end('[]') } }, 10_000)
    res.on('close', () => { clearTimeout(end); if (listening.get(k) === res) listening.delete(k) })
    return pass(room, me)
  }
  if (url.pathname === '/say') {
    const signal = await body(req)
    for (const to of heard.get(room) ?? []) if (to !== me) { const k = key(room, to); waiting.set(k, [...(waiting.get(k) ?? []), signal]); pass(room, to) }
    return res.end()
  }
  if (url.pathname === '/report' && req.method === 'POST') { reports.set(room, { me, ...(await body(req)) }); return res.end() }
  if (url.pathname === '/report') return res.setHeader('Content-Type', 'application/json').end(JSON.stringify(reports.get(room) ?? null))
  res.setHeader('Content-Type', 'text/html').end('<!doctype html><meta charset="utf-8"><div id="root"></div><script src="/page.js"></script>')
}).listen(8797, () => console.log('ready'))
