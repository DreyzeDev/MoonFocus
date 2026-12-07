import { test } from 'node:test'
import assert from 'node:assert/strict'
import { youtubeTrack } from '../src/core/youtube-track.js'

const video = (title, channel = 'Someone') => ({ videoId: 'YQHsXMglC9A', title, channel, durationSec: 367 })

test('splits "Artist - Title" and drops the video labels', () => {
  const track = youtubeTrack(video('Adele - Hello (Official Music Video)', 'AdeleVEVO'))

  assert.equal(track.artist, 'Adele')
  assert.equal(track.title, 'Hello')
  assert.equal(track.key, 'youtube:YQHsXMglC9A')
  assert.equal(track.duration, 367)
})

test('takes the artist from the channel when the title has none', () => {
  assert.equal(youtubeTrack(video('Hello', 'Adele - Topic')).artist, 'Adele')
  assert.equal(youtubeTrack(video('Hello', 'AdeleVEVO')).artist, 'Adele')
})

test('keeps brackets that are part of the name and removes Russian labels', () => {
  assert.equal(youtubeTrack(video('Artist - Song (Remix) (Премьера клипа)')).title, 'Song (Remix)')
})
