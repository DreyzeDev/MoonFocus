/**
 * YouTube's own embedded player, driven through its postMessage protocol. It is on screen whenever a
 * YouTube song is current: in the corner, or in place of the cover in the full player.
 */
import { h } from './dom.js'

const ORIGIN = 'https://www.youtube-nocookie.com'
const STATE = { ended: 0, playing: 1, paused: 2 }

const box = h('div', { id: 'video', hidden: true })
document.body.append(box)

const fresh = () => ({ time: 0, duration: 0, paused: false, ended: false })
let status = fresh()
let frame = null
let hello = 0
let level = 1
let slot = null
let notify = () => {}

export const videoStatus = () => status
export const onVideo = (listener) => { notify = listener }

const post = (message) => frame?.contentWindow?.postMessage(JSON.stringify(message), ORIGIN)
const command = (func, ...args) => post({ event: 'command', func, args })

export function loadVideo(id, volume) {
  stopVideo()
  level = volume
  // A new frame for every song, so nothing from the last one can arrive late.
  frame = h('iframe', {
    src: `${ORIGIN}/embed/${encodeURIComponent(id)}?autoplay=1&enablejsapi=1&playsinline=1&rel=0`,
    allow: 'autoplay; encrypted-media; fullscreen',
    title: 'YouTube player',
  })
  frame.addEventListener('load', () => {
    clearInterval(hello)
    hello = setInterval(() => post({ event: 'listening', id: 'moonfocus', channel: 'widget' }), 250)
  })
  box.append(frame)
  box.hidden = false
  placeVideo()
}

export function stopVideo() {
  clearInterval(hello)
  frame?.remove()
  frame = null
  status = fresh()
  box.hidden = true
}

export function playVideo() {
  status = { ...status, paused: false }
  command('playVideo')
  notify('state')
}

export function pauseVideo() {
  status = { ...status, paused: true }
  command('pauseVideo')
  notify('state')
}

export function seekVideo(seconds) {
  status = { ...status, time: seconds }
  command('seekTo', seconds, true)
  notify('time')
}

export function setVideoVolume(volume) {
  level = volume
  command('setVolume', Math.round(volume * 100))
}

/** Called once the player answers the first time. */
function connected() {
  clearInterval(hello)
  hello = 0
  command('addEventListener', 'onError')
  setVideoVolume(level)
  if (status.paused) command('pauseVideo')
}

function apply(info) {
  const { currentTime, duration, playerState } = info
  if (Number.isFinite(duration) && duration > 0) status = { ...status, duration }
  if (Number.isFinite(currentTime)) {
    status = { ...status, time: currentTime }
    notify('time')
  }
  if (playerState === STATE.playing || playerState === STATE.paused) {
    status = { ...status, paused: playerState === STATE.paused, ended: false }
    notify(playerState === STATE.playing ? 'playing' : 'state')
  } else if (playerState === STATE.ended && !status.ended) {
    status = { ...status, ended: true }
    notify('ended')
  }
}

window.addEventListener('message', (event) => {
  if (event.origin !== ORIGIN || event.source !== frame?.contentWindow) return
  let message
  try {
    message = JSON.parse(event.data)
  } catch {
    return // not part of the player protocol
  }
  if (hello) connected()
  if (message.event === 'onError') notify('error')
  else if (message.info && typeof message.info === 'object') apply(message.info)
})

/** Pass the full player's slot to sit in it, or nothing to move to the corner. */
export function dockVideo(element = null) {
  slot = element
  placeVideo()
}

function placeVideo() {
  const area = slot?.isConnected ? slot.getBoundingClientRect() : null
  box.classList.toggle('in-player', Boolean(area))
  Object.assign(box.style, area
    ? { left: `${area.left}px`, top: `${area.top}px`, width: `${area.width}px`, height: `${area.height}px` }
    : { left: '', top: '', width: '', height: '' })
}

window.addEventListener('resize', placeVideo)
document.getElementById('now').addEventListener('animationend', placeVideo)
