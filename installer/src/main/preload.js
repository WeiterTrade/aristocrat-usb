const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('api', {
  platform: process.platform,
  listDrives: () => ipcRenderer.invoke('list-drives'),
  install: (opts) => ipcRenderer.invoke('install', opts),
  onProgress: (cb) => ipcRenderer.on('progress', (_e, p) => cb(p)),
  minimize: () => ipcRenderer.send('win-minimize'),
  close: () => ipcRenderer.send('win-close')
});
