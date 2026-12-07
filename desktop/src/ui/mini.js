/** The floating mini player. */
import { art, h, icon, iconButton } from './dom.js'
import { duration, isPaused, nowPlaying, position, skip, toggle } from './player.js'

const mini = document.getElementById('mini')
const progress = h('i', { class: 'mini-progress', 'aria-hidden': 'true' })

export function tickMini() {
  progress.style.transform = `scaleX(${duration() ? position() / duration() : 0})`
}

export function renderMini(onOpen) {
  const track = nowPlaying()
  mini.hidden = !track
  if (!track) return
  const label = isPaused() ? 'Play' : 'Pause'
  mini.replaceChildren(
    h('button', { class: 'open', 'aria-label': 'Open player', onclick: onOpen },
      art(track.artwork),
      h('div', {}, h('span', { class: 'name' }, track.title), h('span', { class: 'meta' }, track.artist))),
    h('button', { class: 'icon', 'aria-label': label, title: label, onclick: toggle },
      icon(isPaused() ? 'play' : 'pause', { solid: true })),
    iconButton('next', 'Next', () => skip()),
    progress,
  )
  tickMini()
}
