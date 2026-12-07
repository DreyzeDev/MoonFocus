/** The full-window player with its queue and lyrics views. */
import { currentIndex, fetchLyrics } from '../core/lyrics.js'
import { isLiked, toggleLike } from '../core/library.js'
import { time } from '../core/format.js'
import { art, h, icon, iconButton, state } from './dom.js'
import { getLibrary, update } from './store.js'
import { trackMenu, trackRow } from './components.js'
import {
  back, cycleRepeat, duration, getQueue, isPaused, jumpTo, nowPlaying, position, removeFromQueue,
  seek, setVolume, skip, toggle, toggleShuffle, volume,
} from './player.js'
import { dockVideo } from './youtube-player.js'

const root = document.getElementById('now')
let view = 'player'
let parts = {}
let lyrics = { key: null, lines: [], nodes: [], sung: -1 }

export const isOpen = () => !root.hidden

export function openPlayer() {
  if (!nowPlaying()) return
  view = 'player'
  root.hidden = false
  renderNow()
}

export function closePlayer() {
  root.hidden = true
  dockVideo()
  lyrics = { key: null, lines: [], nodes: [], sung: -1 }
}

/** Escape and the chevron step back: lyrics or queue to the player, the player to the app. */
export function stepBack() {
  if (view === 'player') return closePlayer()
  view = 'player'
  renderNow()
}

const show = (next) => {
  view = view === next ? 'player' : next
  renderNow()
}

const fill = (input) => input.style.setProperty('--fill', `${(input.value / (input.max || 1)) * 100}%`)

/** A colour for the track: the same song always gets the same one. */
const tint = (key) => `hsl(${[...key].reduce((sum, c) => (sum * 31 + c.charCodeAt(0)) % 360, 7)} 32% 42%)`

const head = (title, sub) => h('div', { class: 'player-head' },
  iconButton('down', view === 'lyrics' ? 'Close lyrics' : view === 'queue' ? 'Close queue' : 'Close player', stepBack),
  title ? h('div', {}, h('strong', {}, title), sub && h('span', { class: 'meta' }, sub)) : h('span', { class: 'grabber' }),
  h('span'))

function scrubber() {
  parts.seek = h('input', {
    type: 'range', min: 0, max: 1, step: 0.1, 'aria-label': 'Position',
    oninput: (e) => { seek(Number(e.target.value)); fill(e.target) },
  })
  parts.elapsed = h('span', {}, '0:00')
  parts.left = h('span', {}, '0:00')
  return h('div', {}, parts.seek, h('div', { class: 'times' }, parts.elapsed, parts.left))
}

const playButton = () => h('button', { class: 'play', 'aria-label': isPaused() ? 'Play' : 'Pause', onclick: toggle },
  icon(isPaused() ? 'play' : 'pause', { solid: true }))

function titleRow(track) {
  const liked = isLiked(getLibrary(), track)
  return h('div', { class: 'title-row' },
    h('div', {}, h('span', { class: 'name' }, track.title), h('span', { class: 'meta' }, track.artist)),
    iconButton('heart', 'Like', () => { update((s) => toggleLike(s, track)); renderNow() }, { 'aria-pressed': String(liked) }),
    iconButton('more', 'More', () => trackMenu(track)))
}

function volumeRow() {
  const slider = h('input', {
    type: 'range', min: 0, max: 1, step: 0.01, 'aria-label': 'Volume',
    oninput: (e) => { setVolume(Number(e.target.value)); fill(e.target) },
    onchange: (e) => update((s) => ({ ...s, volume: Number(e.target.value) })),
  })
  slider.value = volume()
  fill(slider)
  return h('div', { class: 'volume-row' }, icon('quiet'), slider, icon('volume'))
}

function toolbar() {
  const { shuffle, repeat } = getQueue()
  const repeatLabel = { off: 'Repeat off', all: 'Repeat all', one: 'Repeat one' }[repeat]
  return h('div', { class: 'toolbar-pill' },
    iconButton('shuffle', 'Shuffle', toggleShuffle, { 'aria-pressed': String(shuffle) }),
    iconButton('lyrics', 'Lyrics', () => show('lyrics')),
    iconButton('queue', 'Queue', () => show('queue'), { 'aria-pressed': String(view === 'queue') }),
    iconButton('repeat', repeatLabel, cycleRepeat, { 'aria-pressed': String(repeat !== 'off') }))
}

const transport = () => h('div', { class: 'transport' },
  iconButton('prev', 'Previous', back), playButton(), iconButton('next', 'Next', () => skip()))

function queueList() {
  const { tracks, index } = getQueue()
  const row = (track, i) => trackRow(track, {
    onPlay: () => jumpTo(i),
    trailing: i === index ? null : iconButton('close', 'Remove from queue', () => removeFromQueue(i)),
  })
  const upNext = tracks.map((track, i) => (i > index ? row(track, i) : null))
  return h('div', { class: 'scroll' },
    h('h2', {}, 'Now playing'), row(tracks[index], index),
    h('h2', {}, 'Up next'), upNext.some(Boolean) ? upNext : state('queue', 'Nothing up next'))
}

const message = (title) => state('lyrics', title)

function showLyricsBody(body, found) {
  if (found.kind === 'synced') {
    lyrics.lines = found.lines
    lyrics.nodes = found.lines.map((l) => h('button', { class: 'line', onclick: () => seek(l.time) }, l.text || '♪'))
    body.replaceChildren(...lyrics.nodes)
    follow()
  } else if (found.kind === 'plain') {
    body.replaceChildren(h('p', { class: 'plain' }, found.text))
  } else {
    body.replaceChildren(message(found.kind === 'instrumental' ? 'This one is instrumental' : 'No lyrics found'))
  }
}

async function lyricsList(track) {
  const body = parts.lyricsBody
  lyrics = { key: track.key, lines: [], nodes: [], sung: -1 }
  body.replaceChildren(message('Looking for lyrics…'))
  try {
    const found = await fetchLyrics(track)
    if (lyrics.key === track.key && body.isConnected) showLyricsBody(body, found)
  } catch (error) {
    console.error('Lyrics failed:', error.message)
    if (body.isConnected) body.replaceChildren(message("Couldn't load lyrics"))
  }
}

/** The cover, as a turning record or flat; a click switches between them. */
function cover(track) {
  // YouTube's player takes the cover's place; see youtube-player.js.
  if (track.provider === 'youtube') return h('div', { class: 'video-slot' })
  const vinyl = getLibrary().vinyl
  const flip = () => {
    update((s) => ({ ...s, vinyl: !s.vinyl }))
    renderNow()
  }
  const props = { 'aria-label': vinyl ? 'Show square cover' : 'Show as vinyl', onclick: flip }
  // Starting the turn at the song's position keeps the record still across redraws.
  return vinyl
    ? h('button', { ...props, class: 'disc', style: `animation-delay:-${position() % 12}s` }, art(track.artwork), h('b'))
    : h('button', { ...props, class: 'flat' }, art(track.artwork))
}

function layout(track) {
  if (view === 'lyrics') {
    parts.lyricsBody = h('div', { class: 'scroll' })
    return [head(track.title, track.artist), parts.lyricsBody, scrubber(), h('div', { class: 'transport' }, playButton())]
  }
  if (view === 'queue') return [head('Queue'), queueList(), titleRow(track), scrubber(), transport(), toolbar()]
  return [head(), h('div', { class: 'cover-wrap' }, cover(track)), titleRow(track), scrubber(), transport(), volumeRow(), toolbar()]
}

export function renderNow() {
  const track = nowPlaying()
  if (root.hidden || !track) return
  parts = {}
  root.classList.toggle('lyrics', view === 'lyrics')
  root.style.setProperty('--tint', tint(track.key))
  root.replaceChildren(h('div', { class: 'column' }, layout(track)))
  dockVideo(root.querySelector('.video-slot'))
  if (view === 'lyrics') lyricsList(track)
  tick()
}

/** Play/pause changed: swap the button without rebuilding the lyrics. */
export function renderPlayState() {
  root.querySelector('.transport .play')?.replaceWith(playButton())
}

function follow() {
  if (!lyrics.lines.length) return
  const index = currentIndex(lyrics.lines, position())
  if (index === lyrics.sung) return
  lyrics.sung = index
  lyrics.nodes.forEach((node, i) => node.classList.toggle('sung', i <= index))
  lyrics.nodes[Math.max(0, index)]?.scrollIntoView({ block: 'center', behavior: 'smooth' })
}

export function tick() {
  if (root.hidden || !parts.seek) return
  const total = duration()
  parts.seek.max = total || 1
  parts.seek.value = position()
  fill(parts.seek)
  parts.elapsed.textContent = time(position())
  parts.left.textContent = `−${time(Math.max(0, total - position()))}`
  if (view === 'lyrics') follow()
}
