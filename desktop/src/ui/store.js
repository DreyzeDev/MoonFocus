/** Shared state. Updates replace objects and tell whoever is listening. */
import * as Library from '../core/library.js'
import { createAudius } from '../core/audius.js'

export const audius = createAudius()

let library = Library.load(localStorage)
let localFiles = []
const listeners = new Set()

export const getLibrary = () => library
export const getFiles = () => localFiles
export const subscribe = (listener) => listeners.add(listener)
const publish = (what) => listeners.forEach((listener) => listener(what))

export function update(change) {
  library = change(library)
  try {
    Library.save(localStorage, library)
  } catch (error) {
    console.error('Library was not saved:', error.message)
  }
  publish('library')
}

const toTrack = (file) => ({
  key: `local:${file.id}`,
  provider: 'local',
  id: file.id,
  title: file.title,
  artist: file.artist,
  artistId: null,
  artwork: null,
  duration: 0,
  stream: `app://moonfocus/local/${file.id}`,
})

export function setFiles(list) {
  localFiles = list.map(toTrack)
  publish('files')
}
