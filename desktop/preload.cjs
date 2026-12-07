const { contextBridge, ipcRenderer } = require('electron')

contextBridge.exposeInMainWorld('moonfocus', {
  listFiles: () => ipcRenderer.invoke('files:list'),
  addFiles: () => ipcRenderer.invoke('files:add'),
  removeFile: (id) => ipcRenderer.invoke('files:remove', id),
  searchYouTube: (query) => ipcRenderer.invoke('youtube:search', query),
  setTitleBar: (color, symbolColor) => ipcRenderer.invoke('window:titlebar', color, symbolColor),
})
