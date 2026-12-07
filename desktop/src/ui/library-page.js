import * as Library from '../core/library.js'
import { closeDialog, h, iconButton, openDialog, state } from './dom.js'
import { getFiles, getLibrary, setFiles, update } from './store.js'
import { artistCards, collectionCards, newPlaylistForm, playButtons, trackRows } from './components.js'

const TABS = [['playlists', 'Playlists'], ['liked', 'Liked'], ['albums', 'Albums'], ['artists', 'Artists'], ['history', 'History'], ['files', 'My Files']]
let openTab = 'playlists'

const list = (tracks, empty, options) => (tracks.length ? [playButtons(tracks), trackRows(tracks, options)] : empty)

const newPlaylist = () => openDialog(
  h('h3', {}, 'New playlist'),
  newPlaylistForm(() => closeDialog()),
  h('button', { class: 'button', onclick: closeDialog }, 'Cancel'))

function filesTab() {
  const add = h('button', { class: 'button primary', onclick: async () => setFiles(await window.moonfocus.addFiles()) }, 'Add music')
  const options = { extra: (track) => [['Remove from My Files', async () => setFiles(await window.moonfocus.removeFile(track.id))]] }
  return [h('div', { class: 'buttons' }, add), list(getFiles(), state('folder', 'No files yet', 'Add audio files from this computer.'), options)]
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
  const { playlists } = getLibrary()
  if (!playlists.length) return state('queue', 'No playlists', 'Create a playlist with the + button.')
  return playlists.map((playlist) => h('section', { class: 'section' },
    h('div', { class: 'head' }, h('h2', {}, playlist.name), deleteButton(playlist)),
    list(playlist.tracks, state('music', 'Empty playlist', 'Use “More” on any song to add it.'), {
      extra: (track) => [['Remove from this playlist', () => update((s) => Library.removeFromPlaylist(s, playlist.id, track.key))]],
    })))
}

export async function library({ go, arg, refresh }) {
  const { liked, history, saved, followed } = getLibrary()
  if (arg && openTab !== arg) openTab = arg
  const content = {
    playlists: playlistsTab,
    liked: () => list(liked, state('heart', 'No liked songs', 'Songs you like show up here.')),
    albums: () => (saved.length ? collectionCards(saved, go, false) : state('music', 'No saved albums', 'Save albums and playlists to find them here.')),
    artists: () => (followed.length ? artistCards(followed, go, false) : state('person', 'Not following anyone', 'Follow artists to find them here.')),
    history: () => list(history, state('queue', 'No listening history', 'Songs you play will show up here.')),
    files: filesTab,
  }
  const select = (id) => () => {
    openTab = id
    refresh({ arg: null })
  }
  return [
    h('div', { class: 'head' }, h('h1', {}, 'Library'), iconButton('plus', 'New playlist', newPlaylist, { class: 'round-button' })),
    h('div', { class: 'chips' }, TABS.map(([id, label]) =>
      h('button', { class: 'chip', 'aria-pressed': String(openTab === id), onclick: select(id) }, label))),
    content[openTab](),
  ]
}
