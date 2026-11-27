const { app, BrowserWindow, ipcMain } = require('electron');
const path = require('path');
const ventoy = require('./ventoy');

let win;

function payloadDir() {
  return app.isPackaged
    ? path.join(process.resourcesPath, 'payload')
    : path.join(__dirname, '..', '..', 'resources', 'payload');
}

function createWindow() {
  win = new BrowserWindow({
    width: 920,
    height: 720,
    resizable: false,
    frame: false,
    backgroundColor: '#0f1419',
    title: 'Aristocrat USB',
    icon: path.join(__dirname, '..', '..', 'build', 'icon.png'),
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false
    }
  });
  win.loadFile(path.join(__dirname, '..', 'renderer', 'index.html'));
}

ipcMain.on('win-minimize', () => { if (win) win.minimize(); });
ipcMain.on('win-close', () => { if (win) win.close(); });

app.whenReady().then(createWindow);

app.on('window-all-closed', () => app.quit());
app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });

ipcMain.handle('list-drives', async () => ventoy.listDrives());

ipcMain.handle('install', async (_evt, opts) => {
  const send = (p) => { if (win && !win.isDestroyed()) win.webContents.send('progress', p); };
  try {
    await ventoy.install(opts, payloadDir(), send);
    return { ok: true };
  } catch (err) {
    return { ok: false, error: String(err && err.message ? err.message : err) };
  }
});
