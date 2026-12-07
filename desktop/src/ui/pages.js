/** Each page takes ({ go, arg }) and returns the nodes to show. */
import { GENRES } from '../core/audius.js'
import { compact, greeting } from '../core/format.js'
import { h } from './dom.js'
import { audius, getLibrary } from './store.js'
import { artistCards, collectionCards, empty, playButtons, section, trackRows } from './components.js'
import { videoSearch } from './video.js'

const title = (text, sub) => [h('div', { class: 'head' }, h('h1', {}, text)), sub && h('p', { class: 'sub' }, sub)]

export async function home({ go }) {
  const charts = await audius.charts()
  const recent = getLibrary().history.slice(0, 5)
  return [
    title(greeting(), 'Full-length songs from Audius'),
    recent.length ? section('Recently played', trackRows(recent)) : null,
    section('Trending artists', artistCards(charts.artists.slice(0, 10), go, true)),
    charts.playlists.length ? section('Trending playlists', collectionCards(charts.playlists, go, true)) : null,
    section('Trending songs', trackRows(charts.tracks)),
  ]
}

export async function explore({ go }) {
  return [
    title('Explore', 'Pick a genre'),
    h('div', { class: 'grid', style: 'margin-top:20px' }, GENRES.map((genre, i) =>
      h('button', { class: 'tile', style: `--hue:${(i * 47 + 205) % 360}`, onclick: () => go('genre', genre) }, genre))),
  ]
}

export async function genre({ arg }) {
  const { tracks } = await audius.charts(arg)
  return [title(arg, 'Trending now'), playButtons(tracks), trackRows(tracks)]
}

export async function artist({ arg }) {
  const { artist: who, tracks } = await audius.artist(arg)
  return [
    title(who.name, `${compact(who.followers)} followers on Audius`),
    playButtons(tracks),
    tracks.length ? trackRows(tracks) : empty('No playable songs here yet'),
  ]
}

export async function collection({ arg }) {
  const { info, tracks } = await audius.collection(arg)
  return [
    title(info.title, `${info.isAlbum ? 'Album' : 'Playlist'} by ${info.creator}`),
    playButtons(tracks),
    tracks.length ? trackRows(tracks) : empty('No playable songs here'),
  ]
}

let lastQuery = ''

function searchResults(found, query, go) {
  const nodes = [
    found.tracks.length ? section('Songs', trackRows(found.tracks)) : null,
    found.artists.length ? section('Artists', artistCards(found.artists.slice(0, 10), go, true)) : null,
    found.albums.length ? section('Albums', collectionCards(found.albums, go)) : null,
    found.playlists.length ? section('Playlists', collectionCards(found.playlists, go)) : null,
  ].filter(Boolean).flat()
  return nodes.length ? nodes : [empty(`Nothing on Audius for “${query}”`)]
}

export async function search({ go }) {
  const results = h('div', {})
  const youtube = h('div', {})
  let latest = 0
  let timer
  const run = async () => {
    const request = ++latest
    const query = lastQuery.trim()
    youtube.replaceChildren(...(query ? videoSearch(query) : []))
    if (!query) return results.replaceChildren(empty('Search songs, artists, albums and playlists'))
    results.replaceChildren(empty('Searching…'))
    try {
      const found = await audius.search(query)
      if (request === latest) results.replaceChildren(...searchResults(found, query, go))
    } catch (error) {
      console.error('Search failed:', error.message)
      if (request !== latest) return
      results.replaceChildren(empty("Search didn't work. Check your connection.", h('button', { class: 'button', onclick: run }, 'Try again')))
    }
  }
  const input = h('input', {
    class: 'field', id: 'searchField', type: 'search', placeholder: 'Search', value: lastQuery, 'aria-label': 'Search',
    oninput: (event) => {
      lastQuery = event.target.value
      clearTimeout(timer)
      timer = setTimeout(run, 350)
    },
  })
  run()
  setTimeout(() => input.focus())
  return [title('Search'), input, results, youtube]
}
