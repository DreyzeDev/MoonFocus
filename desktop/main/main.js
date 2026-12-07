import { app, BrowserWindow, dialog, ipcMain, net, protocol, session, shell } from 'electron'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { AUDIO_TYPES, addPaths, readList, serveAudio, writeList } from './files.js'
import { searchYouTube } from './youtube.js'

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')
const pages = path.join(root, 'src')
const ORIGIN = 'app://moonfocus'

// A real origin (not file://) so modules, storage and CORS behave as on the web.
protocol.registerSchemesAsPrivileged([
  { scheme: 'app', privileges: { standard: true, secure: true, supportFetchAPI: true, corsEnabled: true, stream: true } },
])

let files = []
const listFile = () => path.join(app.getPath('userData'), 'my-files.json')
const publicList = () => files.map(({ id, title, artist }) => ({ id, title, artist }))

async function handle(request) {
  const { pathname } = new URL(request.url)
  if (pathname.startsWith('/local/')) {
    const entry = files.find((f) => f.id === pathname.slice('/local/'.length))
    return entry ? serveAudio(entry, request.headers.get('range')) : new Response('Unknown file', { status: 404 })
  }
  const target = path.join(pages, pathname === '/' ? 'index.html' : decodeURIComponent(pathname))
  if (!target.startsWith(pages + path.sep)) return new Response('Forbidden', { status: 403 })
  return net.fetch(pathToFileURL(target).toString())
}

const saveFiles = async (next) => {
  files = next
  await writeList(listFile(), files)
  return publicList()
}

function registerBridge() {
  ipcMain.handle('files:list', () => publicList())
  ipcMain.handle('files:add', async (event) => {
    const picked = await dialog.showOpenDialog(BrowserWindow.fromWebContents(event.sender), {
      title: 'Add music',
      properties: ['openFile', 'multiSelections'],
      filters: [{ name: 'Audio', extensions: Object.keys(AUDIO_TYPES).map((e) => e.slice(1)) }],
    })
    return picked.canceled ? publicList() : saveFiles(addPaths(files, picked.filePaths))
  })
  // Forgets the entry only: the file on disk is never touched.
  ipcMain.handle('files:remove', (_, id) => saveFiles(files.filter((f) => f.id !== id)))
  ipcMain.handle('youtube:search', async (_, query) => {
    try {
      return await searchYouTube(String(query).slice(0, 200))
    } catch (error) {
      console.error('YouTube search failed:', error.message)
      return { error: "YouTube search isn't available right now." }
    }
  })
  ipcMain.handle('window:titlebar', (event, color, symbolColor) => {
    const hex = /^#[0-9a-f]{6}$/i
    if (hex.test(color) && hex.test(symbolColor)) {
      BrowserWindow.fromWebContents(event.sender)?.setTitleBarOverlay({ color, symbolColor, height: 36 })
    }
  })
}

function createWindow() {
  const window = new BrowserWindow({
    width: 1240,
    height: 800,
    minWidth: 900,
    minHeight: 600,
    backgroundColor: '#040406',
    icon: path.join(pages, 'icon.png'),
    titleBarStyle: 'hidden',
    titleBarOverlay: { color: '#040406', symbolColor: '#ffffff', height: 36 },
    webPreferences: {
      preload: path.join(root, 'preload.cjs'),
      contextIsolation: true,
      sandbox: true,
      nodeIntegration: false,
      autoplayPolicy: 'no-user-gesture-required',
    },
  })
  window.setMenu(null)
  window.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith('https://www.youtube.com/')) shell.openExternal(url)
    return { action: 'deny' }
  })
  window.webContents.on('will-navigate', (event, url) => {
    if (!url.startsWith(ORIGIN)) event.preventDefault()
  })
  window.loadURL(`${ORIGIN}/`)
}

if (!app.requestSingleInstanceLock()) {
  app.quit()
} else {
  app.on('second-instance', () => {
    const [window] = BrowserWindow.getAllWindows()
    if (window?.isMinimized()) window.restore()
    window?.focus()
  })
  app.whenReady().then(async () => {
    files = await readList(listFile())
    protocol.handle('app', handle)
    // YouTube's embedded player requires the embedding app to identify itself.
    session.defaultSession.webRequest.onBeforeSendHeaders(
      { urls: ['https://www.youtube-nocookie.com/*'] },
      (details, done) => done({ requestHeaders: { ...details.requestHeaders, Referer: 'https://moonfocus.moonfacet.com/' } }),
    )
    registerBridge()
    createWindow()
  })
  app.on('window-all-closed', () => app.quit())
}
