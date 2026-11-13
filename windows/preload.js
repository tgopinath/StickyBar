const { contextBridge, ipcRenderer } = require('electron');

const EVENTS = ['window:shown', 'window:hide', 'app:flush', 'system:theme', 'tray:action', 'window:mode'];

contextBridge.exposeInMainWorld('sticky', {
  load: () => ipcRenderer.invoke('store:load'),
  save: (data) => ipcRenderer.invoke('store:save', data),
  hide: () => ipcRenderer.send('window:hide'),
  quit: () => ipcRenderer.send('app:quit'),
  setFullScreen: (on) => ipcRenderer.invoke('window:fullscreen', on),
  getLogin: () => ipcRenderer.invoke('login:get'),
  setLogin: (enabled) => ipcRenderer.invoke('login:set', enabled),
  setShortcut: (accelerator) => ipcRenderer.invoke('shortcut:set', accelerator),
  info: () => ipcRenderer.invoke('system:info'),
  noteMenu: (note) => ipcRenderer.invoke('menu:note', note),
  on: (channel, fn) => {
    if (EVENTS.includes(channel)) ipcRenderer.on(channel, (_e, data) => fn(data));
  },
});
