/** "My Files": audio the user picked. The page only ever sees ids, never paths. */
import { createReadStream } from 'node:fs'
import { readFile, stat, writeFile } from 'node:fs/promises'
import { randomUUID } from 'node:crypto'
import path from 'node:path'
import { Readable } from 'node:stream'

export const AUDIO_TYPES = {
  '.mp3': 'audio/mpeg', '.m4a': 'audio/mp4', '.aac': 'audio/aac', '.wav': 'audio/wav',
  '.flac': 'audio/flac', '.ogg': 'audio/ogg', '.opus': 'audio/ogg',
}

export function addPaths(list, paths, newId = randomUUID) {
  const known = new Set(list.map((f) => f.path))
  const added = paths
    .filter((p) => AUDIO_TYPES[path.extname(p).toLowerCase()] && !known.has(p))
    .map((p) => {
      const name = path.basename(p, path.extname(p))
      const [artist, ...rest] = name.split(' - ')
      return { id: newId(), path: p, artist: rest.length ? artist : 'My Files', title: rest.length ? rest.join(' - ') : name }
    })
  return [...list, ...added]
}

export function parseRange(header, size) {
  const match = /^bytes=(\d*)-(\d*)$/.exec(header ?? '')
  if (!match || (!match[1] && !match[2])) return null
  const start = match[1] ? Number(match[1]) : Math.max(0, size - Number(match[2]))
  const end = match[1] && match[2] ? Math.min(Number(match[2]), size - 1) : size - 1
  return start <= end ? { start, end } : null
}

export async function readList(file) {
  try {
    const list = JSON.parse(await readFile(file, 'utf8'))
    return Array.isArray(list) ? list : []
  } catch (error) {
    if (error.code !== 'ENOENT') console.error('Could not read the file list:', error.message)
    return []
  }
}

export const writeList = (file, list) => writeFile(file, JSON.stringify(list), 'utf8')

/** Serves one picked file, honouring Range so the player can seek. */
export async function serveAudio(entry, rangeHeader) {
  const info = await stat(entry.path).catch(() => null)
  if (!info) return new Response('File moved or deleted', { status: 404 })
  const range = parseRange(rangeHeader, info.size)
  const { start, end } = range ?? { start: 0, end: info.size - 1 }
  const headers = {
    'Content-Type': AUDIO_TYPES[path.extname(entry.path).toLowerCase()],
    'Content-Length': String(end - start + 1),
    'Accept-Ranges': 'bytes',
    ...(range && { 'Content-Range': `bytes ${start}-${end}/${info.size}` }),
  }
  const body = Readable.toWeb(createReadStream(entry.path, { start, end }))
  return new Response(body, { status: range ? 206 : 200, headers })
}
