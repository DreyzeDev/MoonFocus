/** Track rows, cards and the "more" menu shared by every page. */
import * as Library from '../core/library.js'
import { compact, time } from '../core/format.js'
import { art, closeDialog, h, iconButton, openDialog, toast } from './dom.js'
import { getLibrary, update } from './store.js'
import { addToQueue, nowPlaying, playFrom, playNext, shufflePlay } from './player.js'

const menuItem = (label, run) => h('button', { class: 'nav', onclick: () => { closeDialog(); run() } }, label)

export function newPlaylistForm(onCreate) {
  const input = h('input', { class: 'field', placeholder: 'Playlist name', maxlength: 80, required: true, 'aria-label': 'Playlist name' })
  return h('form', {
    onsubmit: (event) => {
      event.preventDefault()
      const name = input.value
      if (!name.trim()) return
      const id = crypto.randomUUID()
      update((s) => Library.createPlaylist(s, name, id))
      onCreate(id)
    },
  }, input, h('button', { class: 'button primary', type: 'submit' }, 'Create playlist'))
}

function trackMenu(track, extra) {
  const addTo = (id) => {
    update((s) => Library.addToPlaylist(s, id, track))
    toast('Added to playlist')
  }
  openDialog(
    h('h3', {}, track.title),
    h('div', { class: 'list' },
      menuItem('Play next', () => playNext(track)),
      menuItem('Add to queue', () => addToQueue(track)),
      getLibrary().playlists.map((p) => menuItem(`Add to “${p.name}”`, () => addTo(p.id))),
      extra.map(([label, run]) => menuItem(label, run))),
    newPlaylistForm((id) => { addTo(id); closeDialog() }),
    h('button', { class: 'button', onclick: closeDialog }, 'Close'),
  )
}

export function trackRows(tracks, { extra = () => [] } = {}) {
  const playingKey = nowPlaying()?.key
  return h('div', { class: 'rows' }, tracks.map((track, index) => {
    const liked = Library.isLiked(getLibrary(), track)
    const play = () => playFrom(tracks, index)
    const like = (event) => {
      update((s) => Library.toggleLike(s, track))
      // Update this heart in place: most pages are not rebuilt when a like changes.
      const button = event.currentTarget
      const now = Library.isLiked(getLibrary(), track)
      button.setAttribute('aria-pressed', String(now))
      button.firstElementChild.classList.toggle('solid', now)
    }
    return h('div', { class: `row${track.key === playingKey ? ' playing' : ''}`, 'data-key': track.key },
      art(track.artwork),
      h('button', { class: 'text track', onclick: play },
        h('span', { class: 'name' }, track.title), h('span', { class: 'meta' }, track.artist)),
      h('div', { class: 'actions' },
        iconButton('heart', 'Like', like, { 'aria-pressed': String(liked) }),
        iconButton('more', 'More', () => trackMenu(track, extra(track))),
        h('span', { class: 'time' }, track.duration ? time(track.duration) : '')))
  }))
}

export const playButtons = (tracks) => tracks.length
  ? h('div', { class: 'toolbar' },
    h('button', { class: 'button primary', onclick: () => playFrom(tracks, 0) }, 'Play'),
    h('button', { class: 'button', onclick: () => shufflePlay(tracks) }, 'Shuffle'))
  : null

const card = (title, meta, image, onclick, round = false) =>
  h('button', { class: `card${round ? ' round' : ''}`, onclick },
    art(image), h('span', { class: 'name' }, title), h('span', { class: 'meta' }, meta))

export const artistCards = (artists, go, oneRow = false) => h('div', { class: `grid${oneRow ? ' one-row' : ''}` },
  artists.map((a) => card(a.name, `${compact(a.followers)} followers`, a.image, () => go('artist', a.id), true)))

export const collectionCards = (lists, go, oneRow = false) => h('div', { class: `grid${oneRow ? ' one-row' : ''}` },
  lists.map((c) => card(c.title, c.creator, c.artwork, () => go('collection', c.id))))

export const section = (title, content) => [h('h2', {}, title), content]

export const empty = (message, action) => h('div', { class: 'state' }, h('p', {}, message), action)
