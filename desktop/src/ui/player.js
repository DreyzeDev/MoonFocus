/** The audio element, the queue and the bottom bar. */
import * as Queue from '../core/queue.js'
import { addHistory, isLiked, toggleLike } from '../core/library.js'
import { time } from '../core/format.js'
import { art, h, icon, iconButton, toast } from './dom.js'
import { getLibrary, subscribe, update } from './store.js'

const audio = document.getElementById('audio')
const bar = document.getElementById('player')
const listeners = new Set()
let queue = Queue.emptyQueue()
let failures = 0
let parts = null

export const getQueue = () => queue
export const nowPlaying = () => Queue.current(queue)
export const position = () => audio.currentTime
export const onPlayer = (listener) => listeners.add(listener)
const publish = (what) => listeners.forEach((listener) => listener(what))

const resume = () => audio.play().catch((error) => console.warn('Playback did not start:', error.message))

function start() {
  const track = nowPlaying()
  if (!track) return
  audio.src = track.stream
  resume()
  update((state) => addHistory(state, track))
  if ('mediaSession' in navigator) {
    navigator.mediaSession.metadata = new MediaMetadata({
      title: track.title, artist: track.artist, artwork: track.artwork ? [{ src: track.artwork }] : [],
    })
  }
  render()
  publish('track')
}

export function playFrom(tracks, index = 0) {
  queue = Queue.createQueue(tracks, index, queue)
  start()
}

export function shufflePlay(tracks) {
  queue = Queue.createQueue(tracks, Math.floor(Math.random() * tracks.length), { ...queue, shuffle: true })
  start()
}

export function toggle() {
  if (!nowPlaying()) return
  if (audio.paused) resume()
  else audio.pause()
}

export function skip({ auto = false } = {}) {
  const following = Queue.next(queue, { auto })
  if (!following) return
  queue = following
  start()
}

export function back() {
  if (audio.currentTime > 3 || queue.index <= 0) {
    audio.currentTime = 0
    return
  }
  queue = Queue.previous(queue)
  start()
}

export const seek = (seconds) => { audio.currentTime = seconds }

function setQueue(next) {
  queue = next
  render()
  publish('queue')
}

export function playNext(track) {
  if (!nowPlaying()) return playFrom([track])
  setQueue(Queue.playNext(queue, track))
  toast('Plays next')
}

export function addToQueue(track) {
  if (!nowPlaying()) return playFrom([track])
  setQueue(Queue.add(queue, track))
  toast('Added to queue')
}

export const removeFromQueue = (index) => setQueue(Queue.removeAt(queue, index))

export function jumpTo(index) {
  queue = Queue.jump(queue, index)
  start()
}

const fill = (input) => input.style.setProperty('--fill', `${(input.value / (input.max || 1)) * 100}%`)

const range = (props) => h('input', { type: 'range', ...props })

function volumeSlider() {
  const slider = range({
    class: 'volume', min: 0, max: 1, step: 0.01, 'aria-label': 'Volume',
    oninput: (e) => { audio.volume = Number(e.target.value); fill(e.target) },
    onchange: (e) => update((state) => ({ ...state, volume: Number(e.target.value) })),
  })
  slider.value = getLibrary().volume
  audio.volume = getLibrary().volume
  fill(slider)
  return slider
}

function build({ onLyrics, onQueue }) {
  parts = {
    now: h('div', { class: 'now' }),
    controls: h('div', { class: 'controls' }),
    elapsed: h('span', { class: 'time' }, '0:00'),
    total: h('span', { class: 'time' }, '0:00'),
    seekBar: range({
      min: 0, max: 1, step: 0.1, value: 0, 'aria-label': 'Position',
      oninput: (e) => { seek(Number(e.target.value)); fill(e.target) },
    }),
  }
  bar.replaceChildren(
    parts.now,
    h('div', { class: 'center' }, parts.controls, h('div', { class: 'seek' }, parts.elapsed, parts.seekBar, parts.total)),
    h('div', { class: 'right' },
      iconButton('lyrics', 'Lyrics', onLyrics),
      iconButton('queue', 'Queue', onQueue),
      icon('volume'), volumeSlider()),
  )
}

function render() {
  const track = nowPlaying()
  bar.hidden = !track
  if (!track) return
  const liked = isLiked(getLibrary(), track)
  parts.now.replaceChildren(
    art(track.artwork),
    h('div', {}, h('span', { class: 'name', id: 'nowTitle' }, track.title), h('span', { class: 'meta' }, track.artist)),
    iconButton('heart', liked ? 'Remove like' : 'Like', () => update((s) => toggleLike(s, track)), { 'aria-pressed': String(liked) }),
  )
  const playLabel = audio.paused ? 'Play' : 'Pause'
  const repeatLabel = { off: 'Repeat off', all: 'Repeat all', one: 'Repeat one' }[queue.repeat]
  parts.controls.replaceChildren(
    iconButton('shuffle', 'Shuffle', () => setQueue(Queue.toggleShuffle(queue)), { 'aria-pressed': String(queue.shuffle) }),
    iconButton('prev', 'Previous', back),
    h('button', { class: 'play', 'aria-label': playLabel, title: playLabel, onclick: toggle },
      icon(audio.paused ? 'play' : 'pause', { solid: true })),
    iconButton('next', 'Next', () => skip()),
    iconButton('repeat', repeatLabel, () => setQueue(Queue.cycleRepeat(queue)), { 'aria-pressed': String(queue.repeat !== 'off') }),
  )
}

function onTime() {
  const total = Number.isFinite(audio.duration) ? audio.duration : nowPlaying()?.duration || 0
  parts.seekBar.max = total || 1
  parts.seekBar.value = audio.currentTime
  fill(parts.seekBar)
  parts.elapsed.textContent = time(audio.currentTime)
  parts.total.textContent = time(total)
  publish('time')
}

export function initPlayer(handlers) {
  build(handlers)
  audio.addEventListener('timeupdate', onTime)
  audio.addEventListener('durationchange', onTime)
  audio.addEventListener('play', render)
  audio.addEventListener('pause', render)
  audio.addEventListener('playing', () => { failures = 0 })
  audio.addEventListener('ended', () => skip({ auto: true }))
  audio.addEventListener('error', () => {
    failures += 1
    toast("This song couldn't be played")
    // Skip past a broken upload, but don't run through the whole queue when offline.
    if (failures < 3) skip()
  })
  subscribe((what) => { if (what === 'library') render() })
  navigator.mediaSession?.setActionHandler('previoustrack', back)
  navigator.mediaSession?.setActionHandler('nexttrack', () => skip())
}
