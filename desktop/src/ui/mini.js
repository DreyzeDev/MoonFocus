/** The floating mini player above the tab bar. */
import { art, h, icon, iconButton } from './dom.js'
import { isPaused, nowPlaying, skip, toggle } from './player.js'

const mini = document.getElementById('mini')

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
  )
}
