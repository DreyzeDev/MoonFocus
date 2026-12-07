/** Audius' public API (no login). Mirrors AudiusProvider in the iOS app. */
const BASE = 'https://api.audius.co/v1'
const APP = 'MoonFocus'

export const GENRES = ['Electronic', 'Hip-Hop/Rap', 'Pop', 'Rock', 'R&B/Soul', 'Alternative', 'House', 'Lo-Fi',
  'Techno', 'Trap', 'Jazz', 'Latin', 'Classical', 'Ambient']

const endpoint = (path, query = {}) => `${BASE}/${path}?${new URLSearchParams({ ...query, app_name: APP })}`

const image = (images) => images?.['480x480'] ?? images?.['1000x1000'] ?? images?.['150x150'] ?? null
const nameOf = (user) => user?.name || user?.handle || 'Unknown Artist'

/** Gated (paid / follower-only) and removed uploads can't be streamed anonymously. */
const isPlayable = (t) => (t.is_streamable ?? true) && (t.access?.stream ?? true) && !t.is_stream_gated && !t.is_delete

export const mapTrack = (t) => ({
  key: `audius:${t.id}`, provider: 'audius', id: t.id,
  title: t.title || 'Unknown Track', artist: nameOf(t.user), artistId: t.user?.id ?? null,
  artwork: image(t.artwork), duration: t.duration ?? 0,
  stream: endpoint(`tracks/${encodeURIComponent(t.id)}/stream`),
})

export const mapArtist = (u) => ({ id: u.id, name: nameOf(u), image: image(u.profile_picture), followers: u.follower_count ?? 0 })

export const mapCollection = (p) => ({
  id: p.id, title: p.playlist_name || 'Playlist', artwork: image(p.artwork),
  creator: nameOf(p.user), isAlbum: p.is_album === true, count: p.track_count ?? 0,
})

const playableTracks = (list) => list.filter(isPlayable).map(mapTrack)

export function createAudius(fetchFn = (...args) => fetch(...args)) {
  /** Audius wraps everything in `data`: an object for some lookups, a list for others. */
  const get = async (path, query) => {
    const response = await fetchFn(endpoint(path, query), { signal: AbortSignal.timeout(12000) })
    if (!response.ok) throw new Error(`Audius answered ${response.status}`)
    const { data } = await response.json()
    return (Array.isArray(data) ? data : [data]).filter((item) => item && typeof item.id === 'string')
  }
  const first = async (path) => {
    const [item] = await get(path)
    if (!item) throw new Error('Not found on Audius')
    return item
  }

  return {
    async search(text, limit = 20) {
      const query = text.trim()
      if (!query) return { tracks: [], artists: [], albums: [], playlists: [] }
      const params = { query, limit }
      const [tracks, users, lists] = await Promise.all([
        get('tracks/search', params), get('users/search', params), get('playlists/search', params),
      ])
      const collections = lists.map(mapCollection)
      return {
        tracks: playableTracks(tracks), artists: users.map(mapArtist),
        albums: collections.filter((c) => c.isAlbum), playlists: collections.filter((c) => !c.isAlbum),
      }
    },
    async charts(genre = null) {
      const uploads = await get('tracks/trending', { limit: 30, ...(genre && { genre }) })
      const users = new Map(uploads.filter((t) => t.user?.id).map((t) => [t.user.id, t.user]))
      // Playlists enrich the front page: their failure must not hide the songs.
      const playlists = genre ? [] : await get('playlists/trending', { limit: 12 }).catch((error) => {
        console.warn('Trending playlists unavailable:', error.message)
        return []
      })
      return {
        tracks: playableTracks(uploads), artists: [...users.values()].map(mapArtist),
        playlists: playlists.map(mapCollection).filter((c) => !c.isAlbum),
      }
    },
    async artist(id) {
      const safe = encodeURIComponent(id)
      const [user, tracks] = await Promise.all([
        first(`users/${safe}`), get(`users/${safe}/tracks`, { limit: 20, sort: 'plays' }),
      ])
      return { artist: mapArtist(user), tracks: playableTracks(tracks) }
    },
    async collection(id) {
      const safe = encodeURIComponent(id)
      const [info, tracks] = await Promise.all([first(`playlists/${safe}`), get(`playlists/${safe}/tracks`)])
      return { info: mapCollection(info), tracks: playableTracks(tracks) }
    },
  }
}
