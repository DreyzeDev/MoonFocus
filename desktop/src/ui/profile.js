/** Profile and Settings. */
import { h, icon } from './dom.js'
import { getLibrary } from './store.js'
import { artistCards, section, trackRows } from './components.js'

const title = (id) => id[0].toUpperCase() + id.slice(1)
const stat = (value, label) => h('div', { class: 'stat' }, h('strong', {}, value), h('span', {}, label))

const link = (lead, name, meta, onclick) => h('button', { class: 'panel', onclick },
  lead, h('div', {}, name, meta && h('span', { class: 'meta' }, meta)), icon('forward'))

export async function profile({ go }) {
  const { plays, listened, liked, followed, playlists, history } = getLibrary()
  return [
    h('div', { class: 'hero-page' },
      h('span', { class: 'avatar' }, icon('person')),
      h('h1', {}, 'Listener'),
      h('p', { class: 'sub' }, `${followed.length} artists followed · ${playlists.length} playlists`),
      h('div', { class: 'stats' },
        stat(String(plays), 'Plays'), stat(`${Math.round(listened / 60)} min`, 'Listened'), stat(String(liked.length), 'Liked'))),
    link(icon('gear'), 'Settings', null, () => go('settings')),
    followed.length ? section('Favorite artists', artistCards(followed, go)) : null,
    history.length ? section('Recently played', trackRows(history.slice(0, 6))) : null,
  ]
}

const source = (name, text) => h('div', { class: 'panel block' }, h('strong', {}, name), h('p', {}, text))

export async function settings({ go }) {
  const { theme, accent } = getLibrary()
  return [
    h('h1', {}, 'Settings'),
    link(h('span', { class: 'swatch-dot' }), 'Appearance', `${title(theme)} theme, ${title(accent)} accent`, () => go('appearance')),
    section('Music sources', h('div', { class: 'section' },
      source('My Files', 'Audio files you add from this computer. Plays in full, works offline.'),
      source('Audius', "Full-length songs uploaded by artists to Audius, mostly independent music. Major-label hits usually aren't there."),
      source('YouTube', "Type a song in Search and press Enter. It plays in YouTube's own player, which stays on screen."))),
  ]
}
