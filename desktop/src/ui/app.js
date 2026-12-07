/** Navigation, the tab bar, keyboard shortcuts and start-up. */
import { h, icon, state } from './dom.js'
import { getLibrary, setFiles, subscribe } from './store.js'
import { back as previousTrack, initPlayer, nowPlaying, onPlayer, setVolume, skip, toggle } from './player.js'
import { renderMini } from './mini.js'
import { isOpen, openPlayer, renderNow, renderPlayState, stepBack, tick } from './now.js'
import { explore, home } from './home.js'
import { artist, collection, genre, search } from './pages.js'
import { library } from './library-page.js'
import { profile, settings } from './profile.js'
import { appearance, applyLook } from './appearance.js'

const PAGES = { home, explore, search, library, profile, genre, artist, collection, settings, appearance }
const TABS = [['home', 'Home'], ['explore', 'Explore'], ['search', 'Search'], ['library', 'Library'], ['profile', 'Profile']]
/** Finger-sized travel before the tab bar reacts, so small jitters do not toggle it. */
const SCROLL_THRESHOLD = 24

const main = document.getElementById('main')
const dock = document.getElementById('dock')
const tabs = document.getElementById('tabs')
let route = { name: 'home', arg: null }
let tab = 'home'
let trail = []
let renderId = 0
let anchor = 0

function renderTabs() {
  tabs.replaceChildren(...TABS.map(([name, label]) => h('button', {
    class: 'tab',
    'aria-current': tab === name ? 'page' : false,
    onclick: () => openTab(name),
  }, icon(name, { solid: tab === name && name !== 'search' && name !== 'library' }), label)))
}

const backRow = () => h('div', { class: 'back-row' },
  h('button', { class: 'round-button', 'aria-label': 'Back', onclick: back }, icon('back')))

async function render({ keepScroll = false } = {}) {
  const id = ++renderId
  const scroll = main.scrollTop
  const { name, arg } = route
  document.body.classList.toggle('focus', name === 'appearance')
  dock.classList.remove('tabs-hidden')
  renderTabs()
  if (!keepScroll) main.replaceChildren(h('div', { class: 'page' }, state('music', 'Loading…')))
  try {
    const refresh = (change = {}) => {
      route = { ...route, ...change }
      render({ keepScroll: true })
    }
    const nodes = await PAGES[name]({ go, arg, refresh })
    if (id !== renderId) return
    const deep = !TABS.some(([tabName]) => tabName === name)
    main.replaceChildren(h('div', { class: name === 'appearance' ? 'page appearance' : 'page' }, deep && backRow(), nodes))
    main.scrollTop = keepScroll ? scroll : 0
    anchor = main.scrollTop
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
  if (TABS.some(([tabName]) => tabName === name)) tab = name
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
  if (TABS.some(([tabName]) => tabName === route.name)) tab = route.name
  render()
}

/** The tab bar leaves while scrolling down and returns while scrolling up. */
function onScroll() {
  const travelled = main.scrollTop - anchor
  if (main.scrollTop <= 0) dock.classList.remove('tabs-hidden')
  else if (Math.abs(travelled) < SCROLL_THRESHOLD) return
  else dock.classList.toggle('tabs-hidden', travelled > 0)
  anchor = main.scrollTop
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
  if (what === 'time') return tick()
  renderMini(openPlayer)
  if (what === 'state') return renderPlayState()
  markPlaying(nowPlaying()?.key)
  renderNow()
})

subscribe((what) => {
  applyLook()
  // Only these pages show library state that must be redrawn; others update themselves.
  const stale = ['appearance', 'settings', 'profile'].includes(route.name)
    || (route.name === 'library' && (what === 'library' || what === 'files'))
  if (stale) render({ keepScroll: true })
})

main.addEventListener('scroll', onScroll, { passive: true })
document.addEventListener('keydown', keys)
document.getElementById('dialog').addEventListener('close', (event) => event.target.replaceChildren())

applyLook()
window.moonfocus.listFiles().then(setFiles).catch((error) => console.error('Could not list files:', error.message))
render()
