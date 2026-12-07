/**
 * Drives the real app against the real Audius and LRCLIB services and takes screenshots.
 * `node e2e/smoke.mjs` tests the sources; `node e2e/smoke.mjs <MoonFocus.exe>` tests a packaged build.
 */
import { _electron as electron } from 'playwright-core'
import assert from 'node:assert/strict'
import { mkdir, mkdtemp, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')
const shots = path.join(root, 'e2e', 'shots')
const executablePath = process.argv[2]
const step = (text) => process.stdout.write(`ok  ${text}\n`)

/** A 40-second tone, so "My Files" has something real to play and seek in. */
function tone(seconds = 40, rate = 8000) {
  const samples = seconds * rate
  const wav = Buffer.alloc(44 + samples * 2)
  wav.write('RIFF', 0)
  wav.writeUInt32LE(36 + samples * 2, 4)
  wav.write('WAVEfmt ', 8)
  for (const [offset, value] of [[16, 16], [24, rate], [28, rate * 2], [40, samples * 2]]) wav.writeUInt32LE(value, offset)
  for (const [offset, value] of [[20, 1], [22, 1], [32, 2], [34, 16]]) wav.writeUInt16LE(value, offset)
  wav.write('data', 36)
  for (let i = 0; i < samples; i += 1) wav.writeInt16LE(Math.round(Math.sin((i / rate) * 2 * Math.PI * 440) * 3000), 44 + i * 2)
  return wav
}

const data = await mkdtemp(path.join(tmpdir(), 'moonfocus-smoke-'))
await mkdir(shots, { recursive: true })
await writeFile(path.join(data, 'Smoke - Tone.wav'), tone())
await writeFile(path.join(data, 'my-files.json'),
  JSON.stringify([{ id: 'tone1', path: path.join(data, 'Smoke - Tone.wav'), artist: 'Smoke', title: 'Tone' }]))

const launch = () => electron.launch({
  ...(executablePath && { executablePath }),
  args: [...(executablePath ? [] : [root]), `--user-data-dir=${data}`],
})

/** Keeps the test window out of the way and silent while someone is using the computer. */
const tuckAway = (app) => app.evaluate(({ BrowserWindow }) => {
  const [window] = BrowserWindow.getAllWindows()
  window.setPosition(-4000, 0)
  window.setSkipTaskbar(true)
  window.webContents.setAudioMuted(true)
})

const problems = []
let app = await launch()
let page = await app.firstWindow()
await tuckAway(app)
page.on('pageerror', (error) => problems.push(error.message))
page.on('console', (message) => { if (message.type() === 'error') problems.push(message.text()) })

const shot = (name) => page.screenshot({ path: path.join(shots, `${name}.png`) })
const nav = (label) => page.locator('#sidebar').getByRole('button', { name: label, exact: true }).click()
const audio = (property) => page.evaluate((p) => document.getElementById('audio')[p], property)
const playedPast = (seconds) => page.waitForFunction((s) => document.getElementById('audio').currentTime > s, seconds, { timeout: 90000 })

const now = page.locator('#now')

try {
  await page.getByRole('heading', { name: 'Trending now' }).waitFor({ timeout: 45000 })
  await page.waitForTimeout(3000)
  await shot('01-home')
  step('home loads the Audius chart')

  const menu = await page.locator('#sidebar').boundingBox()
  assert.ok(menu.x < 40 && menu.height > menu.width * 2, 'the menu must stand on the left')
  await page.locator('.sky .moon').waitFor()
  await page.locator('#main .card').nth(1).scrollIntoViewIfNeeded()
  await page.locator('#main .card').nth(1).hover({ position: { x: 20, y: 20 } })
  await page.waitForTimeout(500)
  assert.notEqual(await page.locator('#main .card').nth(1).evaluate((c) => c.style.getPropertyValue('--ry')), '', 'cards must lean')
  await shot('02-cards')
  await page.evaluate(() => { document.getElementById('main').scrollTop = 0 })
  step('the menu is on the left, Home has a sky and cards lean to the cursor')

  await page.locator('#main button.track').first().click()
  await playedPast(33)
  assert.ok(await audio('duration') > 35, 'expected a full-length song')
  await shot('03-mini-player')
  step(`a full song plays past 33 s (length ${Math.round(await audio('duration'))} s)`)

  await page.getByRole('button', { name: 'Open player' }).click()
  await now.locator('.disc').waitFor()
  const spin = () => now.locator('.disc').evaluate((d) => getComputedStyle(d).animationPlayState)
  assert.equal(await spin(), 'running')
  await page.waitForFunction(() => document.querySelector('#ambient img.on'), null, { timeout: 30000 })
  await page.waitForTimeout(1200)
  await shot('04-player')
  await now.getByRole('button', { name: 'Queue', exact: true }).click()
  await now.getByText('Up next').waitFor()
  await shot('05-queue')
  await now.getByRole('button', { name: 'Pause' }).click()
  assert.equal(await audio('paused'), true)
  await page.waitForFunction(() => document.body.classList.contains('paused'))
  await now.getByRole('button', { name: 'Like', exact: true }).click()
  await now.getByRole('button', { name: 'Close queue' }).click()
  await now.getByRole('button', { name: 'Close player' }).click()
  step('the player and queue open; pause and like work')

  await nav('Explore')
  await page.locator('.tile').first().waitFor()
  await page.waitForTimeout(3000)
  await shot('06-explore')
  await page.locator('.tile', { hasText: 'Lo-Fi' }).click()
  await page.locator('#main .row').first().waitFor({ timeout: 30000 })
  await shot('07-genre')
  step('genres open')

  await nav('Search')
  await page.locator('.tile').first().waitFor()
  await page.waitForTimeout(2000)
  await shot('08-search')
  await page.locator('#searchField').fill('lofi')
  await page.getByRole('heading', { name: 'Songs' }).waitFor({ timeout: 30000 })
  await page.waitForTimeout(2000)
  await shot('09-search-results')
  // The search answer is fixed here (the server's key may be absent); playback is YouTube's real player.
  await app.evaluate(({ ipcMain }) => {
    ipcMain.removeHandler('youtube:search')
    ipcMain.handle('youtube:search', () => ({ videos: [
      { videoId: 'dQw4w9WgXcQ', title: 'Rick Astley - Never Gonna Give You Up (Official Music Video)', channel: 'Rick Astley', durationSec: 213 },
      { videoId: 'YQHsXMglC9A', title: 'Adele - Hello (Official Music Video)', channel: 'AdeleVEVO', durationSec: 367 },
    ] }))
  })
  await page.locator('#searchField').press('Enter')
  await page.locator('#main button.track', { hasText: 'Never Gonna Give You Up' }).click()
  const video = () => page.evaluate(async () => {
    const { position, duration, isPaused, nowPlaying } = await import('app://moonfocus/ui/player.js')
    return { time: position(), duration: duration(), paused: isPaused(), title: nowPlaying().title }
  })
  // waitForFunction does not await an async check, so poll from here.
  const until = async (check, what) => {
    for (let tries = 0; tries < 180; tries += 1) {
      if (await check()) return
      await page.waitForTimeout(500)
    }
    throw new Error(`timed out waiting for ${what}: ${JSON.stringify(await video())}`)
  }
  const videoPast = (seconds) => until(async () => (await video()).time > seconds, `${seconds} s of video`)
  await videoPast(5)
  const corner = await page.locator('#video').boundingBox()
  assert.ok(corner.width >= 200 && corner.height >= 200, 'YouTube needs a player of at least 200x200')
  await shot('09b-youtube-corner')
  await page.getByRole('button', { name: 'Pause', exact: true }).click()
  await page.waitForTimeout(1500)
  const stopped = (await video()).time
  await page.waitForTimeout(1500)
  const after = await video()
  assert.ok(after.time - stopped < 0.3, `pause must stop the video: ${stopped} -> ${JSON.stringify(after)}`)
  await page.getByRole('button', { name: 'Open player' }).click()
  await now.locator('.video-slot').waitFor()
  await page.waitForTimeout(800)
  const slot = await now.locator('.video-slot').boundingBox()
  const placed = await page.locator('#video').boundingBox()
  assert.ok(Math.abs(slot.y - placed.y) < 3 && Math.abs(slot.width - placed.width) < 3, 'the video must sit in the cover place')
  await now.getByRole('button', { name: 'Play', exact: true }).click()
  await videoPast(stopped + 2)
  await shot('09c-youtube-player')
  await page.evaluate(async () => (await import('app://moonfocus/ui/player.js')).seek(209))
  await until(async () => (await video()).title === 'Hello', 'the next song')
  await videoPast(2)
  await now.getByRole('button', { name: 'Close player' }).click()
  await page.getByRole('button', { name: 'Pause', exact: true }).click()
  step('YouTube songs play in the queue: pause, seek, the next one follows by itself')

  await page.locator('#main').getByRole('button', { name: 'Artists', exact: true }).click()
  await page.locator('#main .card.circle').first().click()
  await page.getByRole('button', { name: 'Follow', exact: true }).click()
  await page.getByRole('button', { name: 'Following' }).waitFor()
  await shot('10-artist')
  step('search returns songs; an artist opens and can be followed')

  await nav('Library')
  await page.locator('#main').getByRole('button', { name: 'Liked' }).click()
  await page.locator('#main .row').first().waitFor()
  await page.locator('#main').getByRole('button', { name: 'Artists' }).click()
  await page.locator('#main .card').first().waitFor()
  step('the liked song and followed artist are in Library')
  await page.locator('#main').getByRole('button', { name: 'My Files' }).click()
  await page.locator('#main button.track', { hasText: 'Tone' }).click()
  await playedPast(1)
  assert.equal(await page.locator('#video').isVisible(), false, 'the video must leave for other songs')
  await page.evaluate(() => { document.getElementById('audio').currentTime = 30 })
  await playedPast(31)
  await shot('11-library')
  step('a local file plays and seeks')

  await nav('Profile')
  await page.getByText('1 artists followed').waitFor()
  await shot('12-profile')
  step('profile shows the totals')

  // Synced lyrics: the tone is renamed in the page so LRCLIB finds a real song to follow.
  await page.evaluate(async () => {
    const { nowPlaying } = await import('app://moonfocus/ui/player.js')
    Object.assign(nowPlaying(), { title: 'Never Gonna Give You Up', artist: 'Rick Astley', duration: 213 })
  })
  await page.getByRole('button', { name: 'Open player' }).click()
  await now.getByRole('button', { name: 'Lyrics' }).click()
  await now.locator('.line.sung').first().waitFor({ timeout: 30000 })
  await page.waitForTimeout(1500)
  await shot('13-lyrics')
  await now.getByRole('button', { name: 'Close lyrics' }).click()
  await now.getByRole('button', { name: 'Close player' }).click()
  step('synced lyrics follow the song')

  await page.getByRole('button', { name: /Settings/ }).click()
  await shot('14-settings')
  await page.locator('#main').getByRole('button', { name: /Appearance/ }).click()
  await page.locator('#theme-plum').waitFor()
  assert.equal(await page.locator('#dock').isVisible(), false, 'the mini player must be gone on Appearance')
  assert.equal(await page.locator('#sidebar').isVisible(), false, 'the menu must be gone on Appearance')
  await shot('15-appearance')
  await page.locator('#theme-paper').click()
  await page.locator('#accent-rose').click()
  await page.locator('#effects').click()
  await page.waitForFunction(() => document.documentElement.dataset.effects === 'off')
  assert.equal(await page.locator('#ambient').isVisible(), false)
  await page.locator('#effects').click()
  await page.waitForFunction(() => document.documentElement.dataset.effects === 'on')
  await page.getByRole('button', { name: 'Back' }).click()
  await page.locator('#dock').waitFor({ state: 'visible' })
  await nav('Home')
  await page.getByRole('heading', { name: 'Trending now' }).waitFor({ timeout: 30000 })
  await page.waitForTimeout(2000)
  await shot('16-paper-home')
  step('themes apply, effects switch off and on, the bars return after Back')

  await app.close()
  app = await launch()
  page = await app.firstWindow()
  await tuckAway(app)
  await page.locator('#sidebar .nav').first().waitFor()
  assert.equal(await page.evaluate(() => document.documentElement.dataset.theme), 'paper')
  step('the theme is remembered after a restart')
} catch (error) {
  await shot('failure').catch(() => {})
  process.stdout.write(`FAILED: ${error.message}\n`)
  process.exitCode = 1
} finally {
  await app.close()
  await rm(data, { recursive: true, force: true })
  process.stdout.write(problems.length ? `page errors:\n${problems.join('\n')}\n` : 'no page errors\n')
}
