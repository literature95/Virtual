const { app, BrowserWindow, shell, ipcMain } = require('electron');
const path = require('path');
const http = require('http');
const fs = require('fs');

// 默认启用硬件加速保障 CanvasKit / WebGL 高帧率渲染；支持 --disable-gpu 安全回退
if (process.argv.includes('--disable-gpu')) {
  app.disableHardwareAcceleration();
}

let mainWindow;
let server;

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.wav': 'audio/wav',
  '.mp3': 'audio/mpeg',
  '.ogg': 'audio/ogg',
  '.mp4': 'video/mp4',
  '.woff': 'application/font-woff',
  '.ttf': 'application/font-ttf',
  '.eot': 'application/vnd.ms-fontobject',
  '.otf': 'application/font-otf',
  '.wasm': 'application/wasm'
};

function startLocalServer(publicDir, callback) {
  const srv = http.createServer((req, res) => {
    let reqUrl = decodeURI(req.url.split('?')[0]);
    if (reqUrl === '/') reqUrl = '/index.html';
    
    let filePath = path.join(publicDir, reqUrl);
    
    if (!filePath.startsWith(publicDir)) {
      res.statusCode = 403;
      res.end('Forbidden');
      return;
    }

    fs.stat(filePath, (err, stats) => {
      if (err || !stats.isFile()) {
        filePath = path.join(publicDir, 'index.html');
      }

      const ext = path.extname(filePath).toLowerCase();
      const contentType = MIME_TYPES[ext] || 'application/octet-stream';

      fs.readFile(filePath, (err, data) => {
        if (err) {
          res.statusCode = 500;
          res.end('Error loading file');
          return;
        }
        res.writeHead(200, {
          'Content-Type': contentType,
          'Access-Control-Allow-Origin': '*',
          'Cross-Origin-Embedder-Policy': 'credentialless',
          'Cross-Origin-Opener-Policy': 'same-origin',
          'Cache-Control': 'no-cache'
        });
        res.end(data);
      });
    });
  });

  srv.listen(0, '127.0.0.1', () => {
    const port = srv.address().port;
    callback(port, srv);
  });
}

function createWindow(port) {
  mainWindow = new BrowserWindow({
    width: 1280,
    height: 820,
    minWidth: 860,
    minHeight: 600,
    title: 'Virtual',
    icon: path.join(__dirname, 'icon.png'),
    // 无边框自定义标题栏，原生 Windows 窗口控件集成，彻底移除左上角 Logo 与原生标题栏
    titleBarStyle: 'hidden',
    titleBarOverlay: {
      color: '#0F141C',
      symbolColor: '#CBD5E1',
      height: 35
    },
    webPreferences: {
      nodeIntegration: false,
      contextIsolation: true,
      webSecurity: false,
      preload: path.join(__dirname, 'preload.js')
    },
    autoHideMenuBar: true,
    show: false
  });

  // 日志记录
  const logFile = path.join(__dirname, 'renderer.log');
  mainWindow.webContents.on('console-message', (event, level, message, line, sourceId) => {
    fs.appendFileSync(logFile, `[Console] [${level}] ${message} (${sourceId}:${line})\n`);
  });

  mainWindow.loadURL(`http://127.0.0.1:${port}`);

  mainWindow.once('ready-to-show', () => {
    mainWindow.show();

    // 支持无界面测试截屏
    if (process.env.SCREENSHOT_PATH) {
      setTimeout(async () => {
        try {
          const img = await mainWindow.webContents.capturePage();
          fs.writeFileSync(process.env.SCREENSHOT_PATH, img.toPNG());
          fs.appendFileSync(logFile, `[Screenshot] Captured to ${process.env.SCREENSHOT_PATH}\n`);
          app.quit();
        } catch (e) {
          fs.appendFileSync(logFile, `[Screenshot Error] ${e.message}\n`);
          app.quit();
        }
      }, 5000);
    }
  });

  mainWindow.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith('http:') || url.startsWith('https:')) {
      if (!url.includes('127.0.0.1')) {
        shell.openExternal(url);
        return { action: 'deny' };
      }
    }
    return { action: 'allow' };
  });

  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

// 标题栏动作响应
ipcMain.on('window-action', (event, action, data) => {
  if (!mainWindow) return;
  switch (action) {
    case 'exit':
      app.quit();
      break;
    case 'toggle-fullscreen':
      mainWindow.setFullScreen(!mainWindow.isFullScreen());
      break;
    case 'devtools':
      mainWindow.webContents.toggleDevTools();
      break;
    case 'reload':
      mainWindow.webContents.reload();
      break;
    case 'zoom-in':
      mainWindow.webContents.setZoomLevel(mainWindow.webContents.getZoomLevel() + 0.5);
      break;
    case 'zoom-out':
      mainWindow.webContents.setZoomLevel(mainWindow.webContents.getZoomLevel() - 0.5);
      break;
    case 'reset-zoom':
      mainWindow.webContents.setZoomLevel(0);
      break;
    case 'open-url':
      if (data) shell.openExternal(data);
      break;
  }
});

app.whenReady().then(() => {
  const publicDir = path.join(__dirname, 'public');
  startLocalServer(publicDir, (port, srv) => {
    server = srv;
    createWindow(port);
  });
});

app.on('window-all-closed', () => {
  if (server) server.close();
  if (process.platform !== 'darwin') {
    app.quit();
  }
});
