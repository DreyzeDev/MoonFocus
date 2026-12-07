/** The queue column and the full-window lyrics page. */
import { currentIndex, fetchLyrics } from '../core/lyrics.js'
import { art, h, iconButton } from './dom.js'
import { getQueue, jumpTo, nowPlaying, position, removeFromQueue, seek } from './player.js'

const queuePanel = document.getElementById('queue')
const page = document.getElementById('lyrics')
let lines = []
let lineNodes = []
let sung = -1
let shownKey = null

export function renderQueue() {
  if (queuePanel.hidden) return
  const { tracks, index } = getQueue()
  const row = (track, i) => h('div', { class: `row${i === index ? ' playing' : ''}` },
    art(track.artwork),
    h('button', { class: 'text', onclick: () => jumpTo(i) },
      h('span', { class: 'name' }, track.title), h('span', { class: 'meta' }, track.artist)),
    i === index ? h('span') : iconButton('close', 'Remove from queue', () => removeFromQueue(i)))
  queuePanel.replaceChildren(h('h2', {}, 'Queue'), h('div', { class: 'rows' }, tracks.map(row)))
}

export function toggleQueue() {
  queuePanel.hidden = !queuePanel.hidden
  renderQueue()
}

export const closeLyrics = () => {
  page.hidden = true
  shownKey = null
}
export const lyricsOpen = () => !page.hidden

const message = (text) => h('div', { class: 'state' }, text)

/** A colour for the track: the same song always gets the same one. */
const tint = (key) => `hsl(${[...key].reduce((sum, c) => (sum * 31 + c.charCodeAt(0)) % 360, 7)} 45% 38%)`

function show(body, lyrics) {
  if (lyrics.kind === 'synced') {
    lines = lyrics.lines
    lineNodes = lines.map((l) => h('button', { class: 'line', onclick: () => seek(l.time) }, l.text || '♪'))
    body.replaceChildren(...lineNodes)
    followLyrics()
  } else if (lyrics.kind === 'plain') {
    body.replaceChildren(h('p', { class: 'plain' }, lyrics.text))
  } else {
    body.replaceChildren(message(lyrics.kind === 'instrumental' ? 'This one is instrumental' : 'No lyrics for this song'))
  }
}

export async function showLyrics() {
  const track = nowPlaying()
  if (!track) return closeLyrics()
  page.hidden = false
  shownKey = track.key
  lines = []
  lineNodes = []
  sung = -1
  const body = h('div', {}, message('Looking for lyrics…'))
  page.style.setProperty('--tint', tint(track.key))
  page.replaceChildren(h('header', {},
    h('div', {}, h('strong', {}, track.title), h('div', {}, track.artist)),
    iconButton('close', 'Close lyrics', closeLyrics, { style: 'color:#fff' })), body)
  page.scrollTop = 0
  try {
    const lyrics = await fetchLyrics(track)
    if (shownKey === track.key) show(body, lyrics)
  } catch (error) {
    console.error('Lyrics failed:', error.message)
    if (shownKey === track.key) body.replaceChildren(message("Couldn't load lyrics. Check your connection."))
  }
}

export function followLyrics() {
  if (page.hidden || !lines.length) return
  const index = currentIndex(lines, position())
  if (index === sung) return
  sung = index
  lineNodes.forEach((node, i) => node.classList.toggle('sung', i <= index))
  lineNodes[Math.max(0, index)]?.scrollIntoView({ block: 'center', behavior: 'smooth' })
}
