import { test } from 'node:test'
import assert from 'node:assert/strict'
import * as Q from '../src/core/queue.js'

const t = (id) => ({ key: id })
const keys = (q) => q.tracks.map((x) => x.key)

test('starts at the chosen track', () => {
  const q = Q.createQueue([t('a'), t('b'), t('c')], 1)
  assert.equal(Q.current(q).key, 'b')
})

test('next stops at the end unless repeat is all', () => {
  const q = Q.createQueue([t('a'), t('b')], 1)
  assert.equal(Q.next(q), null)
  assert.equal(Q.current(Q.next({ ...q, repeat: 'all' })).key, 'a')
})

test('repeat one replays only when the track ends by itself', () => {
  const q = { ...Q.createQueue([t('a'), t('b')], 0), repeat: 'one' }
  assert.equal(Q.current(Q.next(q, { auto: true })).key, 'a')
  assert.equal(Q.current(Q.next(q)).key, 'b')
})

test('shuffle keeps the current track first and turning it off restores order', () => {
  const q = Q.createQueue([t('a'), t('b'), t('c')], 2)
  const on = Q.toggleShuffle(q, () => 0)
  assert.equal(Q.current(on).key, 'c')
  assert.equal(on.index, 0)
  const off = Q.toggleShuffle(on)
  assert.deepEqual(keys(off), ['a', 'b', 'c'])
  assert.equal(Q.current(off).key, 'c')
})

test('playNext and add insert without mutating the old queue', () => {
  const q = Q.createQueue([t('a'), t('b')], 0)
  const withNext = Q.add(Q.playNext(q, t('n')), t('z'))
  assert.deepEqual(keys(withNext), ['a', 'n', 'b', 'z'])
  assert.deepEqual(keys(q), ['a', 'b'])
})

test('removing an earlier track keeps the current one playing', () => {
  const q = Q.createQueue([t('a'), t('b'), t('c')], 2)
  assert.equal(Q.current(Q.removeAt(q, 0)).key, 'c')
})
