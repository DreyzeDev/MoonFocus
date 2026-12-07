import { test } from 'node:test'
import assert from 'node:assert/strict'
import * as L from '../src/core/library.js'

const memory = (initial = {}) => {
  const data = new Map(Object.entries(initial))
  return { getItem: (k) => data.get(k) ?? null, setItem: (k, v) => data.set(k, v), data }
}
const track = (key) => ({ key, title: key })

test('liking twice removes the like', () => {
  const once = L.toggleLike(L.defaults(), track('a'))
  assert.equal(L.isLiked(once, track('a')), true)
  assert.equal(L.isLiked(L.toggleLike(once, track('a')), track('a')), false)
})

test('history is newest first, without repeats, and capped', () => {
  let state = L.defaults()
  for (let i = 0; i < 120; i += 1) state = L.addHistory(state, track(`t${i}`))
  state = L.addHistory(state, track('t50'))
  assert.equal(state.history[0].key, 't50')
  assert.equal(state.history.length, 100)
  assert.equal(state.history.filter((t) => t.key === 't50').length, 1)
})

test('playlists do not hold the same song twice', () => {
  const made = L.createPlaylist(L.defaults(), '  Night  ', 'p1')
  const twice = L.addToPlaylist(L.addToPlaylist(made, 'p1', track('a')), 'p1', track('a'))
  assert.equal(twice.playlists[0].name, 'Night')
  assert.equal(twice.playlists[0].tracks.length, 1)
  assert.equal(L.deletePlaylist(twice, 'p1').playlists.length, 0)
})

test('state survives a reload', () => {
  const storage = memory()
  L.save(storage, L.toggleLike(L.defaults(), track('a')))
  assert.equal(L.load(storage).liked[0].key, 'a')
})

test('damaged data is set aside, not thrown away', () => {
  const storage = memory({ moonfocus: '{broken' })
  assert.deepEqual(L.load(storage), L.defaults())
  assert.equal(storage.data.get('moonfocus.damaged'), '{broken')
})

test('following and saving toggle off again', () => {
  const artist = { id: 'u1', name: 'A' }
  const list = { id: 'p1', title: 'B' }
  const on = L.toggleSaved(L.toggleFollow(L.defaults(), artist), list)
  assert.equal(L.isFollowing(on, artist), true)
  assert.equal(L.isSaved(on, list), true)
  const off = L.toggleSaved(L.toggleFollow(on, artist), list)
  assert.deepEqual([off.followed, off.saved], [[], []])
})

test('plays and listening time add up', () => {
  const state = L.addListened(L.addPlay(L.addPlay(L.defaults(), track('a')), track('a')), 90)
  assert.deepEqual([state.plays, state.listened, state.history.length], [2, 90, 1])
})

test('a library saved by the first version still opens', () => {
  const storage = memory({ moonfocus: JSON.stringify({ liked: [track('a')], history: [], playlists: [] }) })
  const state = L.load(storage)
  assert.deepEqual([state.liked.length, state.followed, state.plays], [1, [], 0])
})
