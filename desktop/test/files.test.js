import { test } from 'node:test'
import assert from 'node:assert/strict'
import { addPaths, parseRange } from '../main/files.js'
import { isVideoID } from '../main/youtube.js'

test('reads byte ranges the way the audio element sends them', () => {
  assert.deepEqual(parseRange('bytes=0-', 100), { start: 0, end: 99 })
  assert.deepEqual(parseRange('bytes=10-19', 100), { start: 10, end: 19 })
  assert.deepEqual(parseRange('bytes=-10', 100), { start: 90, end: 99 })
  assert.equal(parseRange('bytes=200-', 100), null)
  assert.equal(parseRange(null, 100), null)
})

test('adds only audio files, once each', () => {
  const once = addPaths([], ['C:/m/Artist - Song.mp3', 'C:/m/notes.txt'], () => 'id1')
  assert.deepEqual(once, [{ id: 'id1', path: 'C:/m/Artist - Song.mp3', artist: 'Artist', title: 'Song' }])
  assert.equal(addPaths(once, ['C:/m/Artist - Song.mp3']).length, 1)
})

test('accepts only YouTube video ids', () => {
  assert.equal(isVideoID('dQw4w9WgXcQ'), true)
  assert.equal(isVideoID('"><script>'), false)
})
