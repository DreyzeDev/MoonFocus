/** Turns a YouTube search result into a song like any other, with names the lyrics search can use. */
const NOISE = /\s*[([][^)\]]*(\b(official|video|audio|lyrics?|visualizer|hd|4k|mv)\b|клип|премьера|текст)[^)\]]*[)\]]/gi

export function youtubeTrack({ videoId, title, channel, durationSec }) {
  const clean = title.replace(NOISE, '').trim() || title
  const split = /^(.+?)\s+[-–—]\s+(.+)$/.exec(clean)
  return {
    key: `youtube:${videoId}`,
    provider: 'youtube',
    id: videoId,
    title: split ? split[2] : clean,
    artist: split ? split[1] : channel.replace(/\s*-\s*Topic$|VEVO$/i, '').trim(),
    artwork: `https://i.ytimg.com/vi/${videoId}/mqdefault.jpg`,
    duration: durationSec || 0,
    stream: null,
  }
}
