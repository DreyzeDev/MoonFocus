/** Likes, history, playlists and settings. Pure updates; `load`/`save` touch storage. */
const KEY = 'moonfocus'
const HISTORY_LIMIT = 100

export const THEMES = ['moon', 'ocean', 'plum', 'forest', 'ember', 'paper']
export const ACCENTS = ['moon', 'ember', 'mint', 'rose']

export const defaults = () => ({
  liked: [], history: [], playlists: [], followed: [], saved: [], plays: 0, listened: 0,
  theme: 'moon', accent: 'moon', volume: 0.8, effects: true, vinyl: true,
})

export const isLiked = (state, track) => state.liked.some((t) => t.key === track.key)

export const toggleLike = (state, track) => ({
  ...state,
  liked: isLiked(state, track) ? state.liked.filter((t) => t.key !== track.key) : [track, ...state.liked],
})

export const addHistory = (state, track) => ({
  ...state,
  history: [track, ...state.history.filter((t) => t.key !== track.key)].slice(0, HISTORY_LIMIT),
})

const toggleById = (list, item) =>
  (list.some((x) => x.id === item.id) ? list.filter((x) => x.id !== item.id) : [item, ...list])

export const isFollowing = (state, artist) => state.followed.some((a) => a.id === artist.id)
export const toggleFollow = (state, artist) => ({ ...state, followed: toggleById(state.followed, artist) })
export const isSaved = (state, collection) => state.saved.some((c) => c.id === collection.id)
export const toggleSaved = (state, collection) => ({ ...state, saved: toggleById(state.saved, collection) })

export const addPlay = (state, track) => ({ ...addHistory(state, track), plays: state.plays + 1 })
export const addListened = (state, seconds) => ({ ...state, listened: state.listened + seconds })

export const createPlaylist = (state, name, id = crypto.randomUUID()) =>
  name.trim() ? { ...state, playlists: [...state.playlists, { id, name: name.trim(), tracks: [] }] } : state

const editPlaylist = (state, id, edit) => ({
  ...state,
  playlists: state.playlists.map((p) => (p.id === id ? { ...p, tracks: edit(p.tracks) } : p)),
})

export const addToPlaylist = (state, id, track) =>
  editPlaylist(state, id, (tracks) => (tracks.some((t) => t.key === track.key) ? tracks : [...tracks, track]))

export const removeFromPlaylist = (state, id, key) => editPlaylist(state, id, (tracks) => tracks.filter((t) => t.key !== key))

export const deletePlaylist = (state, id) => ({ ...state, playlists: state.playlists.filter((p) => p.id !== id) })

export function load(storage) {
  const raw = storage.getItem(KEY)
  if (!raw) return defaults()
  try {
    const saved = { ...defaults(), ...JSON.parse(raw) }
    if (![saved.liked, saved.history, saved.playlists, saved.followed, saved.saved].every(Array.isArray)) throw new Error('unexpected shape')
    return saved
  } catch (error) {
    console.error('Saved library could not be read:', error.message)
    storage.setItem(`${KEY}.damaged`, raw)
    return defaults()
  }
}

export const save = (storage, state) => storage.setItem(KEY, JSON.stringify(state))
