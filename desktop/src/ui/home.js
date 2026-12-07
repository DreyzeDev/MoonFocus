/** Home and Explore, section for section as on the iPhone. */
import { GENRES } from '../core/audius.js'
import { greeting } from '../core/format.js'
import { art, h, icon, iconButton } from './dom.js'
import { audius, getLibrary } from './store.js'
import { artistCards, collectionCards, section, trackCards, trackRows } from './components.js'
import { playFrom, shufflePlay } from './player.js'

function startCard(tracks, go) {
  return h('div', { class: 'hero' },
    h('h2', {}, 'Start listening'),
    h('p', {}, 'Play full songs from independent artists on Audius, pick a genre, or import your own files. Well-known hits can be found through YouTube in Search.'),
    h('div', { class: 'buttons' },
      h('button', { class: 'button primary', onclick: () => playFrom(tracks, 0) }, icon('play', { solid: true }), 'Play'),
      h('button', { class: 'button', onclick: () => shufflePlay(tracks) }, icon('shuffle'), 'Shuffle')),
    h('button', { class: 'link', onclick: () => go('library', 'files') }, icon('folder'), 'Import your own files'))
}

function continueCard(track, history) {
  return section('Continue listening', h('button', { class: 'continue', onclick: () => playFrom(history, 0) },
    art(track.artwork),
    h('div', {}, h('strong', { class: 'name' }, track.title), h('span', { class: 'meta' }, track.artist)),
    icon('play', { solid: true })))
}

const genreChips = (go) => section('Genres', h('div', { class: 'chips' },
  GENRES.slice(0, 8).map((g) => h('button', { class: 'chip', onclick: () => go('genre', g) }, g))))

export async function home({ go }) {
  const charts = await audius.charts()
  const { history } = getLibrary()
  return [
    h('div', { class: 'head' },
      h('div', {}, h('h1', {}, greeting()), h('p', { class: 'sub' }, 'Listener')),
      iconButton('gear', 'Settings', () => go('settings'))),
    history.length ? continueCard(history[0], history) : startCard(charts.tracks, go),
    history.length ? section('Recently played', trackCards(history.slice(0, 12))) : null,
    genreChips(go),
    section('Trending now', trackRows(charts.tracks.slice(0, 9), { numbered: true, columns: true, queue: charts.tracks }), 'Full songs on Audius'),
    section('Popular artists', artistCards(charts.artists.slice(0, 10), go)),
    charts.playlists.length ? section('Featured playlists', collectionCards(charts.playlists, go)) : null,
    h('button', { class: 'deeper', onclick: () => go('explore') },
      h('div', {}, h('strong', {}, 'Go deeper'), h('span', { class: 'meta' }, 'Genres, remixes, DJ mixes and rising artists in Explore.')),
      h('span', { class: 'go' }, icon('forward'))),
  ]
}

export const genreTiles = (go) => h('div', { class: 'tiles' },
  GENRES.map((g) => h('button', { class: 'tile', onclick: () => go('genre', g) }, icon('music'), g)))

/** Shelves load one by one and a failed one simply stays away, so the page never waits for all. */
function lazyShelf(title, load, sub) {
  const holder = h('div', {})
  load().then((content) => { if (content) holder.replaceChildren(section(title, content, sub)) })
    .catch((error) => console.warn(`${title} unavailable:`, error.message))
  return holder
}

const tracksOf = async (request) => {
  const { tracks } = await request
  return tracks.length ? trackCards(tracks.slice(0, 20)) : null
}

/** Who is charting in two genres, smallest audiences first. */
async function risingArtists(go) {
  const [electronic, hiphop] = await Promise.all([audius.charts('Electronic'), audius.charts('Hip-Hop/Rap')])
  const found = new Map([...electronic.artists, ...hiphop.artists].map((a) => [a.id, a]))
  const rising = [...found.values()].sort((a, b) => a.followers - b.followers).slice(0, 12)
  return rising.length ? artistCards(rising, go) : null
}

export async function explore({ go }) {
  return [
    h('div', {}, h('h1', {}, 'Explore'), h('p', { class: 'sub' }, 'Go beyond the charts')),
    section('Genres', genreTiles(go)),
    lazyShelf('Electronic & dance', () => tracksOf(audius.charts('Electronic'))),
    lazyShelf('Hip-hop & rap', () => tracksOf(audius.charts('Hip-Hop/Rap'))),
    lazyShelf('Remixes', () => tracksOf(audius.search('remix', 30))),
    lazyShelf('DJ mixes', () => tracksOf(audius.search('dj mix', 30))),
    lazyShelf('Rising artists', () => risingArtists(go), 'Smaller audiences from what is charting'),
  ]
}
