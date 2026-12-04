const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('desktopHost', {
  sendAction: (action, data) => ipcRenderer.send('window-action', action, data),
  onMaximizeChange: (callback) => {
    ipcRenderer.on('window-maximized', (e, isMaximized) => callback(isMaximized));
  },
  onPinChange: (callback) => {
    ipcRenderer.on('window-pinned', (e, isPinned) => callback(isPinned));
  }
});
