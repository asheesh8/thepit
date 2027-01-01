// Turns a pasted music link into a player address. Players are only ever built
// from a known site's id, so a pasted address is never loaded as a page.
const ID = /^[\w-]+$/

function parseUrl(value = '') {
  try {
    const url = new URL(value)
    return ['http:', 'https:'].includes(url.protocol) ? url : null
  } catch {
    return null
  }
}

function youTubeEmbed(url) {
  const [first, second] = url.pathname.split('/').filter(Boolean)
  const list = url.searchParams.get('list')
  if (list && ID.test(list)) return `https://www.youtube.com/embed/videoseries?list=${list}`
  const id = url.hostname === 'youtu.be' ? first
    : ['embed', 'shorts', 'live'].includes(first) ? second
      : url.searchParams.get('v')
  return id && ID.test(id) ? `https://www.youtube.com/embed/${id}` : ''
}

function spotifyEmbed(url) {
  const match = url.pathname.match(/\/(track|album|playlist|episode|show|artist)\/([A-Za-z0-9]+)\/?$/)
  return match ? `https://open.spotify.com/embed/${match[1]}/${match[2]}` : ''
}

function appleEmbed(url) {
  if (!/^\/[a-z]{2}\/(album|playlist|song|music-video|station|artist)\/[^/]+(\/[\w.-]+)?\/?$/.test(url.pathname)) return ''
  const song = url.searchParams.get('i')
  return `https://embed.music.apple.com${url.pathname}${/^\d+$/.test(song || '') ? `?i=${song}` : ''}`
}

const SITES = {
  'youtube.com': ['youtube', youTubeEmbed],
  'www.youtube.com': ['youtube', youTubeEmbed],
  'm.youtube.com': ['youtube', youTubeEmbed],
  'music.youtube.com': ['youtube', youTubeEmbed],
  'www.youtube-nocookie.com': ['youtube', youTubeEmbed],
  'youtu.be': ['youtube', youTubeEmbed],
  'open.spotify.com': ['spotify', spotifyEmbed],
  'music.apple.com': ['apple', appleEmbed],
  'embed.music.apple.com': ['apple', appleEmbed],
}

// { type: 'youtube' | 'spotify' | 'apple' | 'video' | 'audio', embedUrl }
export function readMusicLink(value = '') {
  const url = parseUrl(value)
  const [type, toEmbed] = (url && Object.hasOwn(SITES, url.hostname) && SITES[url.hostname]) || []
  const embedUrl = toEmbed ? toEmbed(url) : ''
  if (embedUrl) return { type, embedUrl }
  return { type: /\.(mp4|webm|mov|m4v)(\?.*)?$/i.test(value) ? 'video' : 'audio', embedUrl: '' }
}
