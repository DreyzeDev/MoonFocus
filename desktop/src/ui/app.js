/** Navigation, keyboard shortcuts and start-up. */
import { h, icon } from './dom.js'
import { setFiles, subscribe } from './store.js'
import { back as previousTrack, initPlayer, nowPlaying, onPlayer, skip, toggle } from './player.js'
import { closeLyrics, followLyrics, lyricsOpen, renderQueue, showLyrics, toggleQueue } from './panels.js'
import { artist, collection, explore, genre, home, search } from './pages.js'
import { library } from './library-page.js'
import { appearance, applyLook } from './appearance.js'
import { empty } from './components.js'

const PAGES = { home, explore, genre, artist, collection, search, library, appearance }
const NAV = [['home', 'Home'], ['explore', 'Explore'], ['search', 'Search'], ['library', 'Library'], ['appearance', 'Appearance']]

const main = document.getElementById('main')
const sidebar = document.getElementById('sidebar')
let route = { name: 'home', arg: null }
let trail = []
let renderId = 0

function renderSidebar() {
  sidebar.replaceChildren(
    h('div', { class: 'brand' }, h('img', { src: 'icon.png', alt: '' }), 'MoonFocus'),
    ...NAV.map(([name, label]) => h('button', {
      class: `nav${name === 'appearance' ? ' bottom' : ''}`,
      'aria-current': route.name === name ? 'page' : false,
      onclick: () => go(name),
    }, icon(name === 'appearance' ? 'look' : name), label)))
}

const backButton = () => h('button', { class: 'back', 'aria-label': 'Back', onclick: back, style: 'margin-bottom:12px' }, icon('back'))

async function render({ keepScroll = false } = {}) {
  const id = ++renderId
  const scroll = main.scrollTop
  const { name, arg } = route
  document.body.classList.toggle('focus', name === 'appearance')
  renderSidebar()
  if (!keepScroll) main.replaceChildren(empty('Loading…'))
  try {
    const nodes = await PAGES[name]({ go, arg, back, refresh: () => render({ keepScroll: true }) })
    if (id !== renderId) return
    const deep = ['genre', 'artist', 'collection'].includes(name)
    main.replaceChildren(...[deep && backButton(), ...nodes].flat(3).filter(Boolean))
    main.scrollTop = keepScroll ? scroll : 0
  } catch (error) {
    console.error(`Could not open ${name}:`, error)
    if (id !== renderId) return
    main.replaceChildren(empty("This page didn't load. Check your connection.",
      h('button', { class: 'button primary', onclick: () => render() }, 'Try again')))
  }
}

function go(name, arg = null) {
  closeLyrics()
  if (name === route.name && arg === route.arg) return
  trail = [...trail, route]
  route = { name, arg }
  render()
}

function back() {
  route = trail.at(-1) ?? { name: 'home', arg: null }
  trail = trail.slice(0, -1)
  render()
}

/** Marks the playing song without reloading the page. */
const markPlaying = (key) => main.querySelectorAll('.row[data-key]').forEach((row) =>
  row.classList.toggle('playing', row.dataset.key === key))

function keys(event) {
  if (event.target.matches('input') || document.getElementById('dialog').open) return
  if (event.code === 'Space') {
    event.preventDefault()
    toggle()
  } else if (event.ctrlKey && event.code === 'ArrowRight') skip()
  else if (event.ctrlKey && event.code === 'ArrowLeft') previousTrack()
  else if (event.ctrlKey && event.code === 'KeyF') go('search')
  else if (event.code === 'Escape') {
    if (lyricsOpen()) closeLyrics()
    else if (route.name === 'appearance') back()
  }
}

initPlayer({ onLyrics: () => (lyricsOpen() ? closeLyrics() : showLyrics()), onQueue: toggleQueue })
onPlayer((what) => {
  if (what === 'time') return followLyrics()
  renderQueue()
  markPlaying(nowPlaying()?.key)
  if (what === 'track' && lyricsOpen()) showLyrics()
})

subscribe((what) => {
  applyLook()
  // Only these pages show library state that must be redrawn; others update in place.
  const stale = route.name === 'appearance' || (route.name === 'library' && (what === 'library' || what === 'files'))
  if (stale) render({ keepScroll: true })
})

document.addEventListener('keydown', keys)
document.getElementById('dialog').addEventListener('close', (event) => event.target.replaceChildren())

applyLook()
window.moonfocus.listFiles().then(setFiles).catch((error) => console.error('Could not list files:', error.message))
render()
