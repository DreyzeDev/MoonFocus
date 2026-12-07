/** Playback: the queue, played by the audio element or YouTube's player. The screens live in mini.js and now.js. */
import * as Queue from '../core/queue.js'
import { addListened, addPlay } from '../core/library.js'
import { toast } from './dom.js'
import { update } from './store.js'
import { loadVideo, onVideo, pauseVideo, playVideo, seekVideo, setVideoVolume, stopVideo, videoStatus } from './youtube-player.js'

const audio = document.getElementById('audio')
const listeners = new Set()
let queue = Queue.emptyQueue()
let failures = 0
let heard = 0
let lastTime = 0

export const getQueue = () => queue
export const nowPlaying = () => Queue.current(queue)
const isVideo = () => nowPlaying()?.provider === 'youtube'
export const position = () => (isVideo() ? videoStatus().time : audio.currentTime)
export const duration = () => {
  const measured = isVideo() ? videoStatus().duration : audio.duration
  return Number.isFinite(measured) && measured > 0 ? measured : nowPlaying()?.duration || 0
}
export const isPaused = () => (isVideo() ? videoStatus().paused : audio.paused)
export const volume = () => audio.volume
export const setVolume = (value) => {
  audio.volume = value
  setVideoVolume(value)
}
/** Events: 'track', 'queue', 'state' and 'time'. */
export const onPlayer = (listener) => listeners.add(listener)
const publish = (what) => listeners.forEach((listener) => listener(what))

const resume = () => audio.play().catch((error) => console.warn('Playback did not start:', error.message))

/** Adds the time actually heard to the profile totals, in whole seconds. */
export function flushListened() {
  const seconds = Math.floor(heard)
  if (seconds < 1) return
  heard -= seconds
  update((state) => addListened(state, seconds))
}

function start() {
  const track = nowPlaying()
  if (!track) return
  flushListened()
  lastTime = 0
  if (isVideo()) {
    audio.pause()
    audio.removeAttribute('src')
    audio.load()
    loadVideo(track.id, audio.volume)
  } else {
    stopVideo()
    audio.src = track.stream
    resume()
  }
  update((state) => addPlay(state, track))
  if ('mediaSession' in navigator) {
    navigator.mediaSession.metadata = new MediaMetadata({
      title: track.title, artist: track.artist, artwork: track.artwork ? [{ src: track.artwork }] : [],
    })
  }
  publish('track')
}

export function playFrom(tracks, index = 0) {
  if (!tracks.length) return
  queue = Queue.createQueue(tracks, index, queue)
  start()
}

export function shufflePlay(tracks) {
  if (!tracks.length) return
  queue = Queue.createQueue(tracks, Math.floor(Math.random() * tracks.length), { ...queue, shuffle: true })
  start()
}

export function toggle() {
  if (!nowPlaying()) return
  if (isVideo()) return isPaused() ? playVideo() : pauseVideo()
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
  if (position() > 3 || queue.index <= 0) return seek(0)
  queue = Queue.previous(queue)
  start()
}

export const seek = (seconds) => {
  if (isVideo()) seekVideo(seconds)
  else audio.currentTime = seconds
}

function setQueue(next) {
  queue = next
  publish('queue')
}

export const toggleShuffle = () => setQueue(Queue.toggleShuffle(queue))
export const cycleRepeat = () => setQueue(Queue.cycleRepeat(queue))
export const removeFromQueue = (index) => setQueue(Queue.removeAt(queue, index))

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

export function jumpTo(index) {
  queue = Queue.jump(queue, index)
  start()
}

function onTime() {
  const step = position() - lastTime
  lastTime = position()
  // Seeks jump further than a normal tick and are not listening.
  if (step > 0 && step < 2) heard += step
  publish('time')
}

export function initPlayer() {
  audio.addEventListener('timeupdate', onTime)
  audio.addEventListener('durationchange', () => publish('time'))
  audio.addEventListener('play', () => publish('state'))
  audio.addEventListener('pause', () => { flushListened(); publish('state') })
  audio.addEventListener('playing', () => { failures = 0 })
  audio.addEventListener('ended', () => skip({ auto: true }))
  const failed = () => {
    failures += 1
    toast("This song couldn't be played")
    // Skip past a broken upload, but don't run through the whole queue when offline.
    if (failures < 3) skip()
  }
  audio.addEventListener('error', failed)
  onVideo((what) => {
    if (what === 'time') return onTime()
    if (what === 'ended') return skip({ auto: true })
    if (what === 'error') return failed()
    if (what === 'playing') failures = 0
    else flushListened()
    publish('state')
  })
  window.addEventListener('beforeunload', flushListened)
  navigator.mediaSession?.setActionHandler('previoustrack', back)
  navigator.mediaSession?.setActionHandler('nexttrack', () => skip())
}
