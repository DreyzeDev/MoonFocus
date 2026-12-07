import { test } from 'node:test'
import assert from 'node:assert/strict'
import { currentIndex, fetchLyrics, parseLRC } from '../src/core/lyrics.js'

test('parses timestamps, several per line, and offset', () => {
  const lines = parseLRC('[ar:Someone]\n[offset:1000]\n[00:03.00][00:10.00] hey\n[00:05.00] you')
  assert.deepEqual(lines, [{ time: 2, text: 'hey' }, { time: 4, text: 'you' }, { time: 9, text: 'hey' }])
})

test('finds the line being sung', () => {
  const lines = [{ time: 2 }, { time: 4 }]
  assert.equal(currentIndex(lines, 1), -1)
  assert.equal(currentIndex(lines, 4.5), 1)
})

test('falls back to search and keeps only a version of the same length', async () => {
  const fetchFn = async (url) => url.includes('/api/get')
    ? { status: 404, ok: false }
    : { status: 200, ok: true, json: async () => [{ duration: 300, syncedLyrics: '[00:01] wrong' }, { duration: 181, plainLyrics: 'right' }] }
  assert.deepEqual(await fetchLyrics({ title: 'a', artist: 'b', duration: 180 }, fetchFn), { kind: 'plain', text: 'right' })
})
