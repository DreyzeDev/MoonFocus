import { test } from 'node:test'
import assert from 'node:assert/strict'
import { createAudius, mapTrack } from '../src/core/audius.js'

const upload = (extra = {}) => ({
  id: 'x1', title: 'Song', duration: 200, user: { id: 'u1', name: 'Singer' },
  artwork: { '150x150': 's', '480x480': 'm' }, ...extra,
})
const answer = (data, status = 200) => async () => ({ ok: status < 300, status, json: async () => ({ data }) })

test('maps an upload to a full-length track', () => {
  const track = mapTrack(upload())
  assert.equal(track.key, 'audius:x1')
  assert.equal(track.artist, 'Singer')
  assert.equal(track.artwork, 'm')
  assert.match(track.stream, /\/tracks\/x1\/stream\?app_name=MoonFocus$/)
})

test('gated and deleted uploads are not offered', async () => {
  const api = createAudius(answer([upload(), upload({ id: 'g', is_stream_gated: true }), upload({ id: 'd', is_delete: true }), null]))
  const { tracks } = await api.search('song')
  assert.deepEqual(tracks.map((t) => t.id), ['x1'])
})

test('a failed request is reported, not swallowed', async () => {
  await assert.rejects(createAudius(answer([], 500)).charts(), /500/)
})

test('an empty search asks nothing', async () => {
  const api = createAudius(() => assert.fail('no request expected'))
  assert.deepEqual((await api.search('  ')).tracks, [])
})
