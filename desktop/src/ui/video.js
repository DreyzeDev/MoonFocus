/** YouTube search. What it finds are ordinary songs: queue, likes and playlists all work. */
import { youtubeTrack } from '../core/youtube-track.js'
import { h, state } from './dom.js'
import { section, trackRows } from './components.js'

// Pages redraw when the library changes; remembering answers keeps them up and spares the quota.
const found = new Map()

const list = (tracks) => (tracks.length ? trackRows(tracks) : state('music', 'Nothing found on YouTube'))

export function videoSearch(query) {
  const results = h('div', {})
  const button = h('button', {
    id: 'youtubeSearch',
    class: 'button',
    onclick: async () => {
      button.disabled = true
      const answer = await window.moonfocus.searchYouTube(query)
      button.disabled = false
      if (answer.error) return results.replaceChildren(state('music', answer.error))
      found.set(query, answer.videos.map(youtubeTrack))
      button.parentElement.hidden = true
      results.replaceChildren(list(found.get(query)))
    },
  }, `Search YouTube for “${query}”`)
  const buttons = h('div', { class: 'buttons' }, button)
  if (found.has(query)) {
    buttons.hidden = true
    results.replaceChildren(list(found.get(query)))
  }
  return [section('YouTube', h('div', { class: 'section' }, buttons, results))]
}
