/** LRCLIB (lrclib.net) lyrics. Shows only what the database has; nothing is generated. */
const BASE = 'https://lrclib.net/api'

const stamp = (tag) => {
  const match = /^(\d+):(\d+(?:\.\d+)?)$/.exec(tag)
  return match ? Number(match[1]) * 60 + Number(match[2]) : null
}

export function parseLRC(text) {
  let offset = 0
  const lines = []
  for (const raw of text.split(/\r?\n/)) {
    let rest = raw.trim()
    const stamps = []
    let tag
    while ((tag = /^\[([^\]]*)\]/.exec(rest))) {
      rest = rest.slice(tag[0].length)
      const time = stamp(tag[1])
      if (time !== null) stamps.push(time)
      else if (/^offset:/i.test(tag[1])) offset = (Number(tag[1].slice(7)) || 0) / 1000
    }
    for (const time of stamps) lines.push({ time, text: rest.trim() })
  }
  // LRC offset: a positive value makes lyrics appear earlier.
  return lines.map((l) => ({ ...l, time: Math.max(0, l.time - offset) })).sort((a, b) => a.time - b.time)
}

/** Index of the line being sung at `time`, or -1 before the first one. */
export const currentIndex = (lines, time) => lines.findLastIndex((line) => line.time <= time)

const toLyrics = (entry) => {
  const lines = entry.syncedLyrics ? parseLRC(entry.syncedLyrics) : []
  if (lines.length) return { kind: 'synced', lines }
  if (entry.plainLyrics?.trim()) return { kind: 'plain', text: entry.plainLyrics }
  return { kind: entry.instrumental ? 'instrumental' : 'unavailable' }
}

export async function fetchLyrics(track, fetchFn = (...args) => fetch(...args)) {
  const names = { track_name: track.title, artist_name: track.artist }
  const request = async (path, query) => {
    const response = await fetchFn(`${BASE}/${path}?${new URLSearchParams(query)}`, { signal: AbortSignal.timeout(15000) })
    if (response.status === 404) return null
    if (!response.ok) throw new Error(`Lyrics service answered ${response.status}`)
    return response.json()
  }
  const duration = Math.round(track.duration || 0)
  const exact = await request('get', { ...names, ...(duration > 0 && { duration }) })
  if (exact) return toLyrics(exact)
  const list = (await request('search', names)) ?? []
  const close = list.filter((e) => duration <= 0 || Math.abs((e.duration ?? 0) - duration) <= 4)
  const best = close.find((e) => e.syncedLyrics) ?? close.find((e) => e.plainLyrics)
  return best ? toLyrics(best) : { kind: 'unavailable' }
}
