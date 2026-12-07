/** The decorative layer: artwork glow behind the app, the Home sky and cards that lean to the cursor. */
import { greeting } from '../core/format.js'
import { h } from './dom.js'

const ambient = document.getElementById('ambient')
const TILT_DEGREES = 9
let shown = null

/** Washes the window with the colours of the cover that is playing, cross-fading between songs. */
export function setAmbient(url) {
  if (url === shown) return
  shown = url
  const old = [...ambient.children]
  if (url) {
    const layer = h('img', { src: url, alt: '' })
    layer.addEventListener('load', () => {
      layer.classList.add('on')
      old.forEach((node) => node.classList.remove('on'))
    })
    ambient.append(layer)
  } else {
    old.forEach((node) => node.classList.remove('on'))
  }
  setTimeout(() => old.forEach((node) => node.remove()), 1600)
}

const phase = (hour) => {
  if (hour >= 5 && hour < 12) return 'morning'
  if (hour >= 12 && hour < 18) return 'day'
  return hour >= 18 && hour < 23 ? 'evening' : 'night'
}

/** Fixed pseudo-random positions, so the stars do not jump when the page is redrawn. */
const star = (i) => h('i', {
  class: 'star',
  style: `left:${(i * 61 + 17) % 100}%;top:${(i * 37 + 11) % 88}%;animation-delay:${(i % 7) * 0.45}s`,
})

/** The Home banner: a sky that follows the time of day. */
export function sky(subtitle, action, date = new Date()) {
  return h('header', { class: `sky ${phase(date.getHours())}` },
    h('div', { class: 'stars', 'aria-hidden': 'true' }, Array.from({ length: 34 }, (_, i) => star(i)), h('i', { class: 'shooting' })),
    h('div', { class: 'moon', 'aria-hidden': 'true' }),
    h('div', { class: 'sky-text' }, h('h1', {}, greeting(date)), h('p', {}, subtitle)),
    action)
}

function lean(event) {
  const card = event.target.closest?.('.card, .tile')
  if (!card || document.documentElement.dataset.effects === 'off') return
  const box = card.getBoundingClientRect()
  card.style.setProperty('--rx', `${((event.clientY - box.top) / box.height - 0.5) * -TILT_DEGREES}deg`)
  card.style.setProperty('--ry', `${((event.clientX - box.left) / box.width - 0.5) * TILT_DEGREES}deg`)
}

function settle(event) {
  const card = event.target.closest?.('.card, .tile')
  if (!card || card.contains(event.relatedTarget)) return
  card.style.removeProperty('--rx')
  card.style.removeProperty('--ry')
}

export function initEffects(area) {
  area.addEventListener('pointermove', lean, { passive: true })
  area.addEventListener('pointerout', settle, { passive: true })
}
