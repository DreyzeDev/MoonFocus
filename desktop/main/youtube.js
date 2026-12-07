/** YouTube search through the MoonFocus server; the API key stays there. */
const ENDPOINT = 'https://moonfocus.moonfacet.com/api/youtube'

export const isVideoID = (id) => /^[A-Za-z0-9_-]{11}$/.test(id)

export async function searchYouTube(query, fetchFn = fetch) {
  const response = await fetchFn(`${ENDPOINT}?${new URLSearchParams({ q: query })}`, { signal: AbortSignal.timeout(20000) })
  if (response.status === 429) return { error: "Today's YouTube search limit is used up. Try again tomorrow." }
  if (!response.ok) return { error: "YouTube search isn't available right now." }
  const { videos = [] } = await response.json()
  return { videos: videos.filter((v) => isVideoID(v.videoId)) }
}
