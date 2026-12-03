const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('desktopHost', {
  sendAction: (action, data) => ipcRenderer.send('window-action', action, data)
});
