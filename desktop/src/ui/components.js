/** Rows, cards and the "more" menu shared by every screen. */
import * as Library from '../core/library.js'
import { compact } from '../core/format.js'
import { art, closeDialog, h, icon, iconButton, openDialog, toast } from './dom.js'
import { getLibrary, update } from './store.js'
import { addToQueue, nowPlaying, playFrom, playNext, shufflePlay } from './player.js'

const menuItem = (label, run) => h('button', { class: 'menu-item', onclick: () => { closeDialog(); run() } }, label)

export function newPlaylistForm(onCreate = () => {}) {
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

export function trackMenu(track, extra = []) {
  const addTo = (id) => {
    update((s) => Library.addToPlaylist(s, id, track))
    toast('Added to playlist')
  }
  const liked = Library.isLiked(getLibrary(), track)
  openDialog(
    h('h3', {}, track.title),
    h('div', { class: 'list' },
      menuItem('Play next', () => playNext(track)),
      menuItem('Add to queue', () => addToQueue(track)),
      menuItem(liked ? 'Remove like' : 'Like', () => update((s) => Library.toggleLike(s, track))),
      getLibrary().playlists.map((p) => menuItem(`Add to “${p.name}”`, () => addTo(p.id))),
      extra.map(([label, run]) => menuItem(label, run))),
    newPlaylistForm((id) => { addTo(id); closeDialog() }),
    h('button', { class: 'button', onclick: closeDialog }, 'Close'),
  )
}

export function trackRow(track, { number, onPlay, trailing }) {
  const playing = nowPlaying()?.key === track.key
  return h('div', { class: `row${playing ? ' playing' : ''}`, 'data-key': track.key },
    number ? h('span', { class: 'index' }, String(number)) : null,
    art(track.artwork),
    h('button', { class: 'text track', onclick: onPlay },
      h('span', { class: 'name' }, track.title), h('span', { class: 'meta' }, track.artist)),
    trailing)
}

export function trackRows(tracks, { extra = () => [], numbered = false, columns = false, queue = tracks } = {}) {
  return h('div', { class: columns ? 'columns' : 'rows' }, tracks.map((track, index) => trackRow(track, {
    number: numbered ? index + 1 : 0,
    onPlay: () => playFrom(queue, index),
    trailing: h('div', { class: 'actions' }, iconButton('more', 'More', () => trackMenu(track, extra(track)))),
  })))
}

export const playButtons = (tracks) => (tracks.length
  ? h('div', { class: 'buttons' },
    h('button', { class: 'button primary', onclick: () => playFrom(tracks, 0) }, icon('play', { solid: true }), 'Play'),
    h('button', { class: 'button', onclick: () => shufflePlay(tracks) }, icon('shuffle'), 'Shuffle'))
  : null)

export const card = (title, meta, image, onclick, circle = false) =>
  h('button', { class: `card${circle ? ' circle' : ''}`, onclick },
    art(image), h('span', { class: 'name' }, title), h('span', { class: 'meta' }, meta))

const cards = (items, oneRow) => h('div', { class: oneRow ? 'shelf' : 'grid' }, items)

export const artistCards = (artists, go, oneRow = true) =>
  cards(artists.map((a) => card(a.name, `${compact(a.followers)} fans`, a.image, () => go('artist', a.id), true)), oneRow)

export const collectionCards = (lists, go, oneRow = true) =>
  cards(lists.map((c) => card(c.title, c.count ? `${c.count} tracks` : c.creator, c.artwork, () => go('collection', c.id))), oneRow)

export const trackCards = (tracks) =>
  cards(tracks.map((t, i) => card(t.title, t.artist, t.artwork, () => playFrom(tracks, i))), true)

export const section = (title, content, sub) => h('section', { class: 'section' },
  h('h2', {}, title), sub && h('p', { class: 'sub' }, sub), content)
