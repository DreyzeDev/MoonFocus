/** The floating menu on the left, with a highlight that slides to the open section. */
import { h, icon } from './dom.js'
import { getLibrary } from './store.js'

export const SECTIONS = [['home', 'Home'], ['explore', 'Explore'], ['search', 'Search'], ['library', 'Library'], ['profile', 'Profile']]

const root = document.getElementById('sidebar')
let items = []
let list = null
let playlists = null
let navigate = () => {}

const item = (name, label, onclick) => h('button', { class: 'nav', 'data-name': name, title: label, onclick },
  icon(name === 'appearance' ? 'look' : name), h('span', {}, label))

export function initSidebar({ openTab, go }) {
  navigate = go
  items = SECTIONS.map(([name, label]) => item(name, label, () => openTab(name)))
  list = h('div', { class: 'nav-list' }, h('i', { class: 'indicator', 'aria-hidden': 'true' }), items)
  playlists = h('div', { class: 'side-playlists' })
  root.replaceChildren(
    h('div', { class: 'brand' }, h('img', { src: 'icon.png', alt: '' }), h('span', {}, 'MoonFocus')),
    list,
    playlists,
    item('appearance', 'Appearance', () => go('appearance')))
  renderPlaylists()
}

export function renderPlaylists() {
  const saved = getLibrary().playlists
  playlists.replaceChildren(...(saved.length ? [
    h('p', {}, 'Playlists'),
    ...saved.map((p) => h('button', { class: 'side-link', onclick: () => navigate('library', 'playlists') }, p.name)),
  ] : []))
}

export function selectSection(name) {
  items.forEach((node) => {
    if (node.dataset.name === name) node.setAttribute('aria-current', 'page')
    else node.removeAttribute('aria-current')
  })
  list.style.setProperty('--active', SECTIONS.findIndex(([id]) => id === name))
}
