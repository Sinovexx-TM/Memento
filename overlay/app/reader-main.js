/*
 * Light novel reader window (main process side). An opaque window laid over
 * Memento's player, like the overlay: it never takes the keyboard, so Memento
 * stays the active program and passes its keys on. A normal page, so Yomitan
 * scans the book's text directly.
 */
'use strict';

const { BrowserWindow, ipcMain, screen } = require('electron');
const fs = require('fs');
const path = require('path');
const { Epub } = require('./epub.js');

function createReader({ stateFile, postHelper, writeLog, onClosed }) {
    let win = null;
    let loaded = false;
    let rect = null;
    let visible = false;
    let wanted = false;         /* the reader is open in Memento */
    let root = '';
    let books = [];
    let epub = null;
    let lastKey = 0;
    let state = null;

    function loadState() {
        if (!state) {
            try {
                state = JSON.parse(fs.readFileSync(stateFile, 'utf8'));
            } catch (e) {
                state = {};
            }
        }
        return state;
    }

    function findBooks(dir, depth, out) {
        let entries = [];
        try {
            entries = fs.readdirSync(dir, { withFileTypes: true });
        } catch (e) {
            return out;
        }
        for (const entry of entries) {
            const full = path.join(dir, entry.name);
            if (entry.isDirectory() && depth > 0) {
                findBooks(full, depth - 1, out);
            } else if (entry.isFile() && /\.epub$/i.test(entry.name)) {
                out.push(full);
            }
        }
        return out;
    }

    function fromReader(event) {
        return !!win && event.sender === win.webContents;
    }

    ipcMain.handle('reader-books', event => {
        if (!fromReader(event) || !root) {
            return [];
        }
        const order = new Intl.Collator('ja', { numeric: true });
        books = findBooks(root, 4, []).sort((a, b) => order.compare(path.dirname(a), path.dirname(b)) || order.compare(a, b));
        return books.map((file, id) => ({
            id, name: path.basename(file).replace(/\.epub$/i, ''),
            folder: path.relative(root, path.dirname(file)), key: path.basename(file)
        }));
    });
    ipcMain.handle('reader-open', (event, id) => {
        if (!fromReader(event) || !books[id]) {
            return { error: 'No such book' };
        }
        try {
            const next = new Epub(books[id]);
            if (epub) {
                epub.close();
            }
            epub = next;
            return { names: epub.names() };
        } catch (e) {
            writeLog('Reader: ' + e.message);
            return { error: e.message };
        }
    });
    ipcMain.handle('reader-read', (event, name) => fromReader(event) && epub ? epub.read(String(name)) : null);
    ipcMain.handle('reader-state', () => loadState());
    ipcMain.on('reader-save', (event, next) => {
        if (!fromReader(event) || !next || typeof next !== 'object') {
            return;
        }
        state = next;
        try {
            fs.writeFileSync(stateFile + '.tmp', JSON.stringify(state));
            fs.renameSync(stateFile + '.tmp', stateFile);
        } catch (e) {
            writeLog('Reader: place not saved: ' + e.message);
        }
    });
    ipcMain.handle('reader-coverage', async (_event, lines) => {
        try {
            return await postHelper('/coverage', { lines }, 60000);
        } catch (e) {
            return null;
        }
    });
    ipcMain.on('reader-close', event => {
        if (fromReader(event)) {
            wanted = false;
            apply();
            onClosed();
        }
    });

    /* Yomitan's popup only closes on a click: an empty corner of the page */
    function closePopup() {
        for (const type of ['mouseDown', 'mouseUp']) {
            win.webContents.sendInputEvent({ type, x: 1, y: 1, button: 'left', clickCount: 1 });
        }
    }
    ipcMain.on('reader-close-popup', event => {
        if (fromReader(event)) {
            closePopup();
        }
    });

    function create() {
        win = new BrowserWindow({
            width: 1280, height: 720, show: false, frame: false,
            /* See-through only for Memento's rounded bottom corners */
            transparent: true, backgroundColor: '#00000000',
            hasShadow: false, resizable: false, movable: false, minimizable: false,
            maximizable: false, fullscreenable: false, skipTaskbar: true, focusable: false,
            alwaysOnTop: true, title: 'Memento Reader',
            webPreferences: {
                preload: path.join(__dirname, 'reader-preload.js'),
                contextIsolation: true, nodeIntegration: false, backgroundThrottling: false
            }
        });
        win.setAlwaysOnTop(true, 'screen-saver');
        win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
        win.webContents.on('will-navigate', e => e.preventDefault());
        win.webContents.on('did-finish-load', () => { loaded = true; apply(); });
        win.on('closed', () => { win = null; loaded = false; });
        win.loadFile(path.join(__dirname, 'reader.html'));
    }

    /* The page gets no mouse events over Yomitan's popup (a frame), so it is
     * told where the cursor is: {x, y} on the page, or null outside it */
    let lastCursor = '';
    setInterval(() => {
        if (!win || !loaded || !win.isVisible()) {
            return;
        }
        const p = screen.getCursorScreenPoint();
        const b = win.getBounds();
        const x = p.x - b.x, y = p.y - b.y;
        const at = x >= 0 && y >= 0 && x < b.width && y < b.height ? { x, y } : null;
        const key = at ? `${x},${y}` : 'out';
        if (key !== lastCursor) {
            lastCursor = key;
            win.webContents.send('reader', { type: 'cursor', at });
        }
    }, 50);

    function apply() {
        if (!win) {
            return;
        }
        const show = wanted && visible && loaded && rect && rect.w > 0 && rect.h > 0;
        if (show) {
            const b = win.getBounds();
            if (b.x !== rect.x || b.y !== rect.y || b.width !== rect.w || b.height !== rect.h) {
                win.setBounds({ x: rect.x, y: rect.y, width: rect.w, height: rect.h });
                const area = screen.getDisplayMatching(win.getBounds()).workArea;
                win.webContents.send('reader', { type: 'corners', round: rect.w < area.width });
            }
            if (!win.isVisible()) {
                win.showInactive();
                win.setAlwaysOnTop(true, 'screen-saver');
                win.moveTop();
            }
        } else if (win.isVisible()) {
            win.hide();
        }
    }

    return {
        isOpen: () => wanted,
        setWindow(r, show) {
            rect = { x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.w), h: Math.round(r.h) };
            visible = show;
            apply();
        },
        /* {open, root, key, n}: sent again on every key, n counts them */
        message(msg) {
            if (!!msg.open !== wanted) {
                wanted = !!msg.open;
                root = String(msg.root || '');
                lastKey = Number(msg.n) || 0;
                writeLog(`Reader ${wanted ? 'opened' : 'closed'} by Memento`);
                if (wanted && !win) {
                    create();
                } else if (wanted) {
                    win.webContents.send('reader', { type: 'show' });
                }
                apply();
                return;
            }
            if (wanted && win && loaded && msg.n > lastKey) {
                lastKey = msg.n;
                closePopup();
                win.webContents.send('reader', { type: 'key', key: String(msg.key || '') });
            }
        }
    };
}

module.exports = { createReader };
