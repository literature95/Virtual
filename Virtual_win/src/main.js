const { app, BrowserWindow, shell, ipcMain, Tray, Menu } = require('electron');
const path = require('path');
const http = require('http');
const fs = require('fs');

// 单实例锁定：防止重复开启多个进程，避免端口冲突与资源浪费
const gotTheLock = app.requestSingleInstanceLock();
if (!gotTheLock) {
  app.quit();
  process.exit(0);
}

// 默认启用硬件加速保障 CanvasKit / WebGL 高帧率渲染；支持 --disable-gpu 安全回退
if (process.argv.includes('--disable-gpu')) {
  app.disableHardwareAcceleration();
}

let mainWindow;
let server;
let tray = null;
app.isQuitting = false;

// 读取上次窗口位置与大小
function getWindowState() {
  try {
    const stateFilePath = path.join(app.getPath('userData'), 'window-state.json');
    if (fs.existsSync(stateFilePath)) {
      const data = JSON.parse(fs.readFileSync(stateFilePath, 'utf8'));
      if (data && typeof data.width === 'number' && typeof data.height === 'number') {
        return data;
      }
    }
  } catch (e) {}
  return { width: 1280, height: 820 };
}

// 保存窗口位置与大小
function saveWindowState() {
  if (!mainWindow) return;
  try {
    const isMaximized = mainWindow.isMaximized();
    const bounds = mainWindow.getNormalBounds ? mainWindow.getNormalBounds() : mainWindow.getBounds();
    const data = {
      isMaximized,
      ...bounds
    };
    const stateFilePath = path.join(app.getPath('userData'), 'window-state.json');
    fs.writeFileSync(stateFilePath, JSON.stringify(data));
  } catch (e) {}
}

function createTray() {
  const iconPath = path.join(__dirname, 'icon.png');
  if (!fs.existsSync(iconPath)) return;

  try {
    tray = new Tray(iconPath);
    const contextMenu = Menu.buildFromTemplate([
      {
        label: '打开 Virtual',
        click: () => {
          if (mainWindow) {
            if (!mainWindow.isVisible()) mainWindow.show();
            if (mainWindow.isMinimized()) mainWindow.restore();
            mainWindow.focus();
          }
        }
      },
      {
        label: '重新加载',
        click: () => {
          if (mainWindow) mainWindow.webContents.reload();
        }
      },
      { type: 'separator' },
      {
        label: '退出 Virtual',
        click: () => {
          app.isQuitting = true;
          app.quit();
        }
      }
    ]);

    tray.setToolTip('Virtual - 桌面端');
    tray.setContextMenu(contextMenu);

    tray.on('double-click', () => {
      if (mainWindow) {
        if (!mainWindow.isVisible()) {
          mainWindow.show();
        }
        if (mainWindow.isMinimized()) {
          mainWindow.restore();
        }
        mainWindow.focus();
      }
    });
  } catch (e) {
    console.error('Tray creation error:', e);
  }
}

app.on('second-instance', () => {
  if (mainWindow) {
    if (mainWindow.isMinimized()) mainWindow.restore();
    if (!mainWindow.isVisible()) mainWindow.show();
    mainWindow.focus();
  }
});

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
        const reqExt = path.extname(reqUrl).toLowerCase();
        // 如果是静态资源或非 HTML 文件的缺失请求，返回真实的 404，禁止重定向至 index.html
        if (reqUrl.startsWith('/assets/') || (reqExt && reqExt !== '.html')) {
          res.statusCode = 404;
          res.end('Not Found');
          return;
        }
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
  const state = getWindowState();

  mainWindow = new BrowserWindow({
    x: state.x,
    y: state.y,
    width: state.width || 1280,
    height: state.height || 820,
    minWidth: 860,
    minHeight: 600,
    title: 'Virtual',
    icon: path.join(__dirname, 'icon.png'),
    // 无边框沉浸顶栏，由 Flutter 统一渲染顶栏与窗口控件，移除原生系统按钮叠加
    titleBarStyle: 'hidden',
    webPreferences: {
      nodeIntegration: false,
      contextIsolation: true,
      webSecurity: false,
      preload: path.join(__dirname, 'preload.js')
    },
    autoHideMenuBar: true,
    show: false
  });

  Menu.setApplicationMenu(null);
  mainWindow.setMenuBarVisibility(false);

  if (state.isMaximized) {
    mainWindow.maximize();
  }

  // 关闭前保存窗口大小与位置；未明确退出时拦截并最小化隐藏至系统托盘
  mainWindow.on('close', (event) => {
    saveWindowState();
    if (!app.isQuitting) {
      event.preventDefault();
      mainWindow.hide();
      return false;
    }
  });

  // 日志记录：安全写入用户数据目录，避免安装目录只读环境导致的异常
  const logFile = path.join(app.getPath('userData'), 'renderer.log');
  mainWindow.webContents.on('console-message', (event, level, message, line, sourceId) => {
    try {
      fs.appendFileSync(logFile, `[Console] [${level}] ${message} (${sourceId}:${line})\n`);
    } catch (_) {}
  });

  const initialRoute = process.env.TEST_ROUTE || '';
  mainWindow.loadURL(`http://127.0.0.1:${port}${initialRoute}`);

  mainWindow.once('ready-to-show', () => {
    mainWindow.show();

    // 支持无界面测试截屏
    if (process.env.SCREENSHOT_PATH) {
      const waitMs = parseInt(process.env.SCREENSHOT_WAIT || '7000', 10);
      setTimeout(async () => {
        try {
          const img = await mainWindow.webContents.capturePage();
          fs.writeFileSync(process.env.SCREENSHOT_PATH, img.toPNG());
          fs.appendFileSync(logFile, `[Screenshot] Captured to ${process.env.SCREENSHOT_PATH}\n`);
          app.isQuitting = true;
          app.quit();
        } catch (e) {
          fs.appendFileSync(logFile, `[Screenshot Error] ${e.message}\n`);
          app.isQuitting = true;
          app.quit();
        }
      }, waitMs);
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

  mainWindow.on('maximize', () => {
    if (mainWindow && mainWindow.webContents) {
      mainWindow.webContents.send('window-maximized', true);
    }
  });

  mainWindow.on('unmaximize', () => {
    if (mainWindow && mainWindow.webContents) {
      mainWindow.webContents.send('window-maximized', false);
    }
  });

  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

// 标题栏动作响应
ipcMain.on('window-action', (event, action, data) => {
  if (!mainWindow) return;
  switch (action) {
    case 'minimize':
      mainWindow.minimize();
      break;
    case 'maximize':
      if (mainWindow.isMaximized()) {
        mainWindow.unmaximize();
      } else {
        mainWindow.maximize();
      }
      break;
    case 'close':
      mainWindow.close();
      break;
    case 'pin':
      const isPinned = !mainWindow.isAlwaysOnTop();
      mainWindow.setAlwaysOnTop(isPinned);
      if (mainWindow && mainWindow.webContents) {
        mainWindow.webContents.send('window-pinned', isPinned);
      }
      break;
    case 'exit':
      app.isQuitting = true;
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
      if (data && typeof data === 'string' && (data.startsWith('http://') || data.startsWith('https://'))) {
        shell.openExternal(data);
      }
      break;
  }
});

app.whenReady().then(() => {
  createTray();
  const publicDir = path.join(__dirname, 'public');
  startLocalServer(publicDir, (port, srv) => {
    server = srv;
    createWindow(port);
  });
});

// 保证在系统关机、明确退出或托盘退出时允许正常关闭进程
app.on('before-quit', () => {
  app.isQuitting = true;
});

app.on('window-all-closed', () => {
  if (server) server.close();
  if (tray) {
    tray.destroy();
    tray = null;
  }
  if (process.platform !== 'darwin') {
    app.quit();
  }
});
