'use strict';

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('readerBridge', {
    onMessage: callback => ipcRenderer.on('reader', (_e, msg) => callback(msg)),
    books: () => ipcRenderer.invoke('reader-books'),
    open: id => ipcRenderer.invoke('reader-open', id),
    read: name => ipcRenderer.invoke('reader-read', name),
    state: () => ipcRenderer.invoke('reader-state'),
    cover: id => ipcRenderer.invoke('reader-cover', id),
    session: (kind, session) => ipcRenderer.send('reader-session', kind, session),
    save: state => ipcRenderer.send('reader-save', state),
    closePopup: () => ipcRenderer.send('reader-close-popup'),
    close: () => ipcRenderer.send('reader-close'),
    highlight: texts => ipcRenderer.invoke('highlight', texts),
    coverage: lines => ipcRenderer.invoke('reader-coverage', lines),
    mark: m => ipcRenderer.invoke('mark', m),
    log: message => ipcRenderer.send('log', 'reader: ' + message)
});
