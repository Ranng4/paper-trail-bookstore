const { app, BrowserWindow } = require('electron')

const url = new URL('/desk', process.env.BOOKSTORE_URL || 'http://127.0.0.1:8420')

app.disableHardwareAcceleration()
let deskWindow

function openDesk() {
  deskWindow = new BrowserWindow({
    width: 1390,
    height: 920,
    minWidth: 720,
    minHeight: 580,
    title: '纸间书店 · 工作台',
    backgroundColor: '#f6f2e9',
    webPreferences: { nodeIntegration: false, contextIsolation: true, sandbox: true },
  })
  const window = deskWindow
  window.once('closed', () => { deskWindow = undefined })
  window.removeMenu()
  window.webContents.setWindowOpenHandler(() => ({ action: 'deny' }))
  window.webContents.on('will-navigate', (event, destination) => {
    if (new URL(destination).origin !== url.origin) event.preventDefault()
  })
  window.webContents.session.setPermissionRequestHandler((_contents, _permission, respond) => respond(false))
  void window.loadURL(url.href).catch(() => {
    const errorPage = '<meta charset="utf-8"><title>纸间书店工作台</title><p style="font:18px sans-serif;padding:2rem">无法连接书店服务器。启动服务后，关闭并重新打开工作台。</p>'
    void window.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(errorPage)}`)
  })
}

app.whenReady().then(openDesk)
app.on('window-all-closed', () => app.quit())
