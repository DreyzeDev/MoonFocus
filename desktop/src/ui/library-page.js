import * as Library from '../core/library.js'
import { h } from './dom.js'
import { getFiles, getLibrary, setFiles, update } from './store.js'
import { empty, newPlaylistForm, playButtons, trackRows } from './components.js'

const TABS = { liked: 'Liked', playlists: 'Playlists', history: 'History', files: 'My Files' }
let openTab = 'liked'

const list = (tracks, message, options) => (tracks.length ? [playButtons(tracks), trackRows(tracks, options)] : [empty(message)])

function filesTab() {
  const add = h('button', { class: 'button primary', onclick: async () => setFiles(await window.moonfocus.addFiles()) }, 'Add music')
  const options = { extra: (track) => [['Remove from My Files', async () => setFiles(await window.moonfocus.removeFile(track.id))]] }
  return [h('div', { class: 'toolbar' }, add), list(getFiles(), 'Add audio files from this computer', options)]
}

function deleteButton(playlist) {
  return h('button', {
    class: 'chip',
    onclick: (event) => {
      // Two clicks, so a playlist is never lost to a slip.
      if (event.target.dataset.armed) return update((s) => Library.deletePlaylist(s, playlist.id))
      event.target.dataset.armed = 'yes'
      event.target.textContent = 'Click again to delete'
    },
  }, 'Delete')
}

function playlistsTab() {
  const playlists = getLibrary().playlists.map((playlist) => h('section', {},
    h('div', { class: 'toolbar' }, h('h2', { style: 'margin:0 8px 0 0' }, playlist.name), deleteButton(playlist)),
    list(playlist.tracks, 'No songs yet. Use “More” on any song to add it.', {
      extra: (track) => [['Remove from this playlist', () => update((s) => Library.removeFromPlaylist(s, playlist.id, track.key))]],
    })))
  // Creating a playlist changes the library, which redraws this page.
  return [h('div', { class: 'toolbar' }, newPlaylistForm(() => {})), playlists.length ? playlists : [empty('No playlists yet')]]
}

export async function library({ refresh }) {
  const { liked, history } = getLibrary()
  const content = {
    liked: () => list(liked, 'Songs you like show up here'),
    playlists: playlistsTab,
    history: () => list(history, 'Nothing played yet'),
    files: filesTab,
  }
  return [
    h('div', { class: 'head' }, h('h1', {}, 'Library')),
    h('div', { class: 'toolbar' }, Object.entries(TABS).map(([id, label]) =>
      h('button', { class: 'chip', 'aria-pressed': String(openTab === id), onclick: () => { openTab = id; refresh() } }, label))),
    content[openTab](),
  ]
}
