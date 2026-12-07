/** Navigation, keyboard shortcuts and start-up. */
import { h, icon, state } from './dom.js'
import { getLibrary, setFiles, subscribe } from './store.js'
import { back as previousTrack, initPlayer, isPaused, nowPlaying, onPlayer, setVolume, skip, toggle } from './player.js'
import { renderMini, tickMini } from './mini.js'
import { SECTIONS, initSidebar, renderPlaylists, selectSection } from './sidebar.js'
import { initEffects, setAmbient } from './effects.js'
import { isOpen, openPlayer, renderNow, renderPlayState, stepBack, tick } from './now.js'
import { explore, home } from './home.js'
import { artist, collection, genre, search } from './pages.js'
import { library } from './library-page.js'
import { profile, settings } from './profile.js'
import { appearance, applyLook } from './appearance.js'

const PAGES = { home, explore, search, library, profile, genre, artist, collection, settings, appearance }
const main = document.getElementById('main')
let route = { name: 'home', arg: null }
let tab = 'home'
let trail = []
let renderId = 0

const isSection = (name) => SECTIONS.some(([id]) => id === name)

const backRow = () => h('div', { class: 'back-row' },
  h('button', { class: 'round-button', 'aria-label': 'Back', onclick: back }, icon('back')))

async function render({ keepScroll = false } = {}) {
  const id = ++renderId
  const scroll = main.scrollTop
  const { name, arg } = route
  document.body.classList.toggle('focus', name === 'appearance')
  selectSection(tab)
  if (!keepScroll) main.replaceChildren(h('div', { class: 'page' }, state('music', 'Loading…')))
  try {
    const refresh = (change = {}) => {
      route = { ...route, ...change }
      render({ keepScroll: true })
    }
    const nodes = await PAGES[name]({ go, arg, refresh })
    if (id !== renderId) return
    const deep = !isSection(name)
    const classes = ['page', name === 'appearance' && 'appearance', !keepScroll && 'enter'].filter(Boolean).join(' ')
    main.replaceChildren(h('div', { class: classes }, deep && backRow(), nodes))
    main.scrollTop = keepScroll ? scroll : 0
  } catch (error) {
    console.error(`Could not open ${name}:`, error)
    if (id !== renderId) return
    main.replaceChildren(h('div', { class: 'page' }, name === route.name && trail.length ? backRow() : null,
      state('music', "This page didn't load", 'Check your connection.'),
      h('button', { class: 'button primary', onclick: () => render() }, 'Try again')))
  }
}

function go(name, arg = null) {
  if (name === route.name && arg === route.arg) return
  trail = [...trail, route]
  route = { name, arg }
  if (isSection(name)) tab = name
  render()
}

function openTab(name) {
  trail = []
  tab = name
  route = { name, arg: null }
  render()
}

function back() {
  route = trail.at(-1) ?? { name: tab, arg: null }
  trail = trail.slice(0, -1)
  if (isSection(route.name)) tab = route.name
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
  else if (event.ctrlKey && event.code === 'KeyF') openTab('search')
  else if (event.code === 'Escape') {
    if (isOpen()) stepBack()
    else if (trail.length) back()
  }
}

initPlayer()
setVolume(getLibrary().volume)
onPlayer((what) => {
  if (what === 'time') {
    tickMini()
    return tick()
  }
  document.body.classList.toggle('paused', isPaused())
  setAmbient(nowPlaying()?.artwork ?? null)
  renderMini(openPlayer)
  if (what === 'state') return renderPlayState()
  markPlaying(nowPlaying()?.key)
  renderNow()
})

initSidebar({ openTab, go })
initEffects(main)
subscribe((what) => {
  applyLook()
  renderPlaylists()
  // Only these pages show library state that must be redrawn; others update themselves.
  const stale = ['appearance', 'settings', 'profile'].includes(route.name)
    || (route.name === 'library' && (what === 'library' || what === 'files'))
  if (stale) render({ keepScroll: true })
})

document.addEventListener('keydown', keys)
document.getElementById('dialog').addEventListener('close', (event) => event.target.replaceChildren())

applyLook()
window.moonfocus.listFiles().then(setFiles).catch((error) => console.error('Could not list files:', error.message))
render()
