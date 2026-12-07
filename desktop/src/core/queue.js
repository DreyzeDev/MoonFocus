/** The play queue. Every function returns a new queue and leaves the old one alone. */

const shuffled = (items, random) => {
  const out = [...items]
  for (let i = out.length - 1; i > 0; i -= 1) {
    const j = Math.floor(random() * (i + 1))
    ;[out[i], out[j]] = [out[j], out[i]]
  }
  return out
}

export const emptyQueue = () => ({ tracks: [], original: [], index: -1, shuffle: false, repeat: 'off' })

export function createQueue(tracks, start = 0, base = emptyQueue(), random = Math.random) {
  const queue = { ...base, tracks: [...tracks], original: [...tracks], index: tracks.length ? start : -1 }
  return base.shuffle ? shuffleFromCurrent(queue, random) : queue
}

const shuffleFromCurrent = (queue, random) => {
  const now = queue.tracks[queue.index]
  const rest = queue.tracks.filter((_, i) => i !== queue.index)
  return { ...queue, tracks: now ? [now, ...shuffled(rest, random)] : rest, index: now ? 0 : -1, shuffle: true }
}

export const current = (queue) => queue.tracks[queue.index] ?? null

/** Returns null when there is nothing further to play. */
export function next(queue, { auto = false } = {}) {
  if (!queue.tracks.length) return null
  if (auto && queue.repeat === 'one') return { ...queue }
  if (queue.index + 1 < queue.tracks.length) return { ...queue, index: queue.index + 1 }
  return queue.repeat === 'all' ? { ...queue, index: 0 } : null
}

export const previous = (queue) => ({ ...queue, index: Math.max(0, queue.index - 1) })

export function toggleShuffle(queue, random = Math.random) {
  if (!queue.shuffle) return shuffleFromCurrent(queue, random)
  const now = current(queue)
  return { ...queue, tracks: [...queue.original], index: now ? queue.original.indexOf(now) : -1, shuffle: false }
}

export const cycleRepeat = (queue) => ({ ...queue, repeat: { off: 'all', all: 'one', one: 'off' }[queue.repeat] })

const insert = (list, at, item) => [...list.slice(0, at), item, ...list.slice(at)]

export const playNext = (queue, track) => ({
  ...queue,
  tracks: insert(queue.tracks, queue.index + 1, track),
  original: [...queue.original, track],
})

export const add = (queue, track) => ({ ...queue, tracks: [...queue.tracks, track], original: [...queue.original, track] })

export const jump = (queue, index) => (queue.tracks[index] ? { ...queue, index } : queue)

export function removeAt(queue, at) {
  const gone = queue.tracks[at]
  if (!gone || at === queue.index) return queue
  const o = queue.original.indexOf(gone)
  return {
    ...queue,
    tracks: queue.tracks.filter((_, i) => i !== at),
    original: queue.original.filter((_, i) => i !== o),
    index: at < queue.index ? queue.index - 1 : queue.index,
  }
}
