/** Search and the genre, artist and album pages. Each returns the nodes to show. */
import * as Library from '../core/library.js'
import { compact } from '../core/format.js'
import { art, h, icon, iconButton, state } from './dom.js'
import { audius, getLibrary, update } from './store.js'
import { artistCards, collectionCards, playButtons, section, trackRows } from './components.js'
import { genreTiles } from './home.js'
import { videoSearch } from './video.js'

export async function genre({ arg }) {
  const { tracks } = await audius.charts(arg)
  return [h('h1', {}, arg), playButtons(tracks),
    tracks.length ? trackRows(tracks, { numbered: true }) : state('music', 'Nothing trending here')]
}

/** Follow / Save buttons relabel themselves, so the page is not reloaded. */
function toggleButton({ isOn, change, on, off }) {
  const button = h('button', {})
  const paint = () => {
    const active = isOn(getLibrary())
    button.className = `button${active ? '' : ' primary'}`
    button.replaceChildren(icon(active ? 'check' : 'plus'), active ? on : off)
  }
  button.addEventListener('click', () => { update(change); paint() })
  paint()
  return button
}

export async function artist({ arg }) {
  const { artist: who, tracks } = await audius.artist(arg)
  const picture = art(who.image)
  picture.classList.add('round')
  return [
    h('div', { class: 'hero-page' },
      picture, h('h1', {}, who.name), h('p', { class: 'sub' }, `${compact(who.followers)} fans`),
      h('div', { class: 'buttons' },
        toggleButton({ isOn: (s) => Library.isFollowing(s, who), change: (s) => Library.toggleFollow(s, who), on: 'Following', off: 'Follow' }),
        h('div', {}, playButtons(tracks)))),
    tracks.length ? section('Popular', trackRows(tracks, { numbered: true })) : state('music', 'No playable songs here yet'),
  ]
}

export async function collection({ arg }) {
  const { info, tracks } = await audius.collection(arg)
  return [
    h('div', { class: 'hero-page' },
      art(info.artwork), h('h1', {}, info.title),
      h('p', { class: 'sub' }, `${info.isAlbum ? 'Album' : 'Playlist'} by ${info.creator} · ${tracks.length} tracks`),
      playButtons(tracks),
      toggleButton({ isOn: (s) => Library.isSaved(s, info), change: (s) => Library.toggleSaved(s, info), on: 'Saved', off: 'Save' })),
    tracks.length ? trackRows(tracks, { numbered: true }) : state('music', 'No playable songs here'),
  ]
}

const SCOPES = [['all', 'All'], ['tracks', 'Songs'], ['artists', 'Artists'], ['albums', 'Albums'], ['playlists', 'Playlists']]
let lastQuery = ''
let scope = 'all'

function searchResults(found, query, go) {
  const wanted = (name) => (scope === 'all' || scope === name) && found[name].length
  const nodes = [
    wanted('tracks') ? section('Songs', trackRows(found.tracks.slice(0, scope === 'all' ? 5 : 50), { queue: found.tracks })) : null,
    wanted('artists') ? section('Artists', artistCards(found.artists, go, scope === 'all')) : null,
    wanted('albums') ? section('Albums', collectionCards(found.albums, go, scope === 'all')) : null,
    wanted('playlists') ? section('Playlists', collectionCards(found.playlists, go, scope === 'all')) : null,
  ].filter(Boolean)
  return nodes.length ? nodes : [state('search', 'Nothing found', `Audius has nothing for “${query}”`)]
}

function idle(go) {
  const artists = h('div', {})
  audius.charts().then(({ artists: list }) => artists.replaceChildren(section('Trending artists', h('div', { class: 'chips' },
    list.slice(0, 8).map((a) => h('button', { class: 'chip', onclick: () => go('artist', a.id) }, a.name))))))
    .catch((error) => console.warn('Trending artists unavailable:', error.message))
  const tiles = genreTiles(go)
  tiles.querySelectorAll('.tile').forEach((tile) => { tile.classList.add('plain'); tile.querySelector('svg').remove() })
  return [artists, section('Browse genres', tiles)]
}

export async function search({ go }) {
  const results = h('div', { class: 'section' })
  const chips = h('div', { class: 'chips' })
  let latest = 0
  let timer

  const renderChips = () => chips.replaceChildren(...SCOPES.map(([id, label]) => h('button', {
    class: 'chip', 'aria-pressed': String(scope === id), onclick: () => { scope = id; run() },
  }, label)))

  const run = async () => {
    const request = ++latest
    const query = lastQuery.trim()
    chips.hidden = !query
    renderChips()
    if (!query) return results.replaceChildren(...idle(go))
    results.replaceChildren(state('search', 'Searching…'))
    try {
      const found = await audius.search(query)
      if (request === latest) results.replaceChildren(...videoSearch(query), ...searchResults(found, query, go))
    } catch (error) {
      console.error('Search failed:', error.message)
      if (request !== latest) return
      results.replaceChildren(state('search', "Search didn't work", 'Check your connection.'),
        h('button', { class: 'button', onclick: run }, 'Try again'))
    }
  }

  const type = (value) => {
    lastQuery = value
    clearTimeout(timer)
    timer = setTimeout(run, 350)
  }
  const input = h('input', {
    id: 'searchField', placeholder: 'Songs, artists, albums, playlists', value: lastQuery, 'aria-label': 'Search',
    oninput: (event) => type(event.target.value),
    // Enter also asks YouTube; typing alone does not, because its daily quota is small.
    onkeydown: async (event) => {
      if (event.key !== 'Enter') return
      clearTimeout(timer)
      await run()
      results.querySelector('#youtubeSearch')?.click()
    },
  })
  const clear = iconButton('close', 'Clear search', () => { input.value = ''; type(''); input.focus() })
  run()
  setTimeout(() => input.focus())
  return [h('label', { class: 'search' }, icon('search'), input, clear), chips, results]
}
