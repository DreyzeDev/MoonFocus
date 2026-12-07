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
const nav = (label) => page.locator('#sidebar').getByRole('button', { name: label }).click()
const audio = (property) => page.evaluate((p) => document.getElementById('audio')[p], property)
const playedPast = (seconds) => page.waitForFunction((s) => document.getElementById('audio').currentTime > s, seconds, { timeout: 90000 })

try {
  await page.getByRole('heading', { name: 'Trending songs' }).waitFor({ timeout: 45000 })
  await page.waitForTimeout(3000)
  await shot('01-home')
  step('home loads the Audius chart')

  const songs = page.getByRole('heading', { name: 'Trending songs' }).locator('xpath=following-sibling::div[1]')
  await songs.locator('button.track').first().click()
  await playedPast(33)
  assert.ok(await audio('duration') > 35, 'expected a full-length song')
  await shot('02-playing')
  step(`a full song plays past 33 s (length ${Math.round(await audio('duration'))} s)`)

  await page.getByRole('button', { name: 'Queue', exact: true }).click()
  await page.locator('#queue .row').first().waitFor()
  await shot('03-queue')
  await page.getByRole('button', { name: 'Queue', exact: true }).click()
  await page.getByRole('button', { name: 'Pause' }).click()
  assert.equal(await audio('paused'), true)
  step('queue opens and pause works')

  await page.locator('#player').getByRole('button', { name: 'Like' }).click()
  await nav('Explore')
  await page.locator('.tile').first().waitFor()
  await shot('04-explore')
  await page.getByRole('button', { name: 'Lo-Fi' }).click()
  await page.locator('#main .row').first().waitFor({ timeout: 30000 })
  await shot('05-genre')
  step('genres open')

  await nav('Search')
  await page.locator('#searchField').fill('Rick Astley Never Gonna Give You Up')
  await page.getByRole('button', { name: /Search YouTube for/ }).click()
  await page.locator('#main').getByText(/YouTube search|No videos|limit/).or(page.locator('#main h2:text("YouTube") ~ div .row')).first().waitFor({ timeout: 30000 })
  await page.locator('#searchField').fill('lofi')
  await page.getByRole('heading', { name: 'Songs' }).waitFor({ timeout: 30000 })
  await page.waitForTimeout(2000)
  await shot('06-search')
  step('search returns songs')

  await nav('Library')
  await page.locator('#main .row').first().waitFor()
  step('the liked song is in Library')
  await page.getByRole('button', { name: 'My Files' }).click()
  await page.locator('#main button.track', { hasText: 'Tone' }).click()
  await playedPast(1)
  await page.evaluate(() => { document.getElementById('audio').currentTime = 30 })
  await playedPast(31)
  await shot('07-my-files')
  step('a local file plays and seeks')

  await page.getByRole('button', { name: 'Lyrics' }).click()
  await page.locator('#lyrics .state, #lyrics .line, #lyrics .plain').first().waitFor()
  await page.getByRole('button', { name: 'Close lyrics' }).click()
  step('lyrics page opens and closes')

  // Synced lyrics: a well-known song that LRCLIB has, looked up under that name while the tone plays.
  await page.evaluate(async () => {
    const { fetchLyrics } = await import('app://moonfocus/core/lyrics.js')
    const lyrics = await fetchLyrics({ title: 'Never Gonna Give You Up', artist: 'Rick Astley', duration: 213 })
    if (lyrics.kind !== 'synced') throw new Error(`expected synced lyrics, got ${lyrics.kind}`)
  })
  step('synced lyrics are fetched from LRCLIB')

  await nav('Appearance')
  await page.locator('#theme-plum').waitFor()
  assert.equal(await page.locator('#sidebar').isVisible(), false, 'sidebar must be gone on Appearance')
  assert.equal(await page.locator('#player').isVisible(), false, 'player must be gone on Appearance')
  await shot('08-appearance')
  await page.locator('#theme-paper').click()
  await page.locator('#accent-rose').click()
  await shot('09-appearance-paper')
  await page.getByRole('button', { name: 'Back' }).click()
  await page.locator('#player').waitFor({ state: 'visible' })
  await shot('10-paper-library')
  step('themes apply; sidebar and player return after Back')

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
