/** YouTube search and YouTube's own embedded player. Music pauses while a video is open. */
import { time } from '../core/format.js'
import { art, closeDialog, h, openDialog, state } from './dom.js'
import { section } from './components.js'

function openVideo(video) {
  document.getElementById('audio').pause()
  openDialog(
    h('iframe', {
      src: `https://www.youtube-nocookie.com/embed/${video.videoId}?autoplay=1`,
      allow: 'autoplay; encrypted-media; fullscreen',
      title: video.title,
    }),
    h('button', { class: 'button', onclick: closeDialog }, 'Close video'),
  )
}

const row = (video) => h('div', { class: 'row' },
  art(`https://i.ytimg.com/vi/${video.videoId}/mqdefault.jpg`),
  h('button', { class: 'text', onclick: () => openVideo(video) },
    h('span', { class: 'name' }, video.title), h('span', { class: 'meta' }, `${video.channel} · ${time(video.durationSec)}`)))

export function videoSearch(query) {
  const results = h('div', { class: 'rows' })
  const button = h('button', {
    class: 'button',
    onclick: async () => {
      button.disabled = true
      const answer = await window.moonfocus.searchYouTube(query)
      button.disabled = false
      if (answer.error) results.replaceChildren(state('music', answer.error))
      else results.replaceChildren(...(answer.videos.length ? answer.videos.map(row) : [state('music', 'No videos found')]))
    },
  }, `Search YouTube for “${query}”`)
  return [section('YouTube', h('div', { class: 'section' }, h('div', { class: 'buttons' }, button), results))]
}
