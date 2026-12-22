/*
 * Memento Yomitan overlay (fork).
 *
 * A see-through, always-on-top window over Memento's player. Memento sends
 * the text it shows (subtitles or manga bubbles) with the exact screen box of
 * every character; the page lays invisible text on those boxes so the real,
 * unmodified Yomitan extension can scan it. The window lets clicks through
 * everywhere except over that text and Yomitan's popup.
 *
 * Talks to Memento over a local TCP connection (port given as --port=N),
 * one JSON object per line:
 *   Memento -> overlay: window {x,y,w,h,visible}, text {blocks}, debug {on},
 *                       openSettings, quit
 *   overlay -> Memento: ready {extension}, hover {on}, popup {open},
 *                       noteAdded {time, fields[, held, note]}, log {message}
 *
 * Cards from subtitles are held (review later): Yomitan's addNote never
 * reaches Anki; it gets a made-up success from heldServer and Memento gets
 * the whole note (held: true) to add once it's reviewed.
 *
 * Yomitan runs as a separate program (GPL-3); nothing of it is copied here.
 */
'use strict';

const { app, BrowserWindow, session, screen, ipcMain } = require('electron');
const net = require('net');
const path = require('path');
const fs = require('fs');
const { createReader } = require('./reader-main.js');

/* Own profile folder next to Memento's config, so Yomitan's dictionaries and
 * settings survive updates and don't mix with any other Electron app. */
const configRoot = path.join(process.env.LOCALAPPDATA || app.getPath('appData'), 'memento');
app.setPath('userData', process.env.MEMENTO_OVERLAY_PROFILE ||
    path.join(configRoot, 'yomitan-overlay'));

if (!app.requestSingleInstanceLock()) {
    app.quit();
}

/* Transparent windows need the GPU compositor; keep it on but don't let a
 * hidden window throttle timers (the cursor poll must keep running). */
app.commandLine.appendSwitch('disable-renderer-backgrounding');

const portArg = process.argv.find(a => a.startsWith('--port='));
const port = portArg ? Number(portArg.slice(7)) : 0;

let overlay = null;
let settingsWindow = null;
let extension = null;
let socket = null;
let inbuf = '';

let windowRect = null;          /* {x,y,w,h} in screen DIPs */
let wantVisible = false;
let ignoring = true;            /* click-through state */
let popupOpen = false;
let lastCursor = '';
let lastHiddenWhy = '';
/* The last text Memento sent was subtitles (manga sends no font) */
let subtitleText = false;

function send(obj) {
    if (socket && !socket.destroyed) {
        socket.write(JSON.stringify(obj) + '\n');
    }
}

/* %LOCALAPPDATA%\memento\yomitan-overlay\overlay.log, restarted each run */
const logPath = path.join(app.getPath('userData'), 'overlay.log');
try {
    fs.mkdirSync(path.dirname(logPath), { recursive: true });
    fs.writeFileSync(logPath, '');
} catch (e) { /* no log then */ }

function writeLog(message) {
    try {
        fs.appendFileSync(logPath, `${new Date().toISOString()} ${message}\n`);
    } catch (e) { /* ignore */ }
}

function log(message) {
    writeLog(message);
    send({ type: 'log', message: String(message) });
}

/* Every page and worker's console (overlay page, Yomitan's background,
 * its settings page and popups) goes to the log */
app.on('web-contents-created', (_event, wc) => {
    wc.on('console-message', (details) => {
        const d = details && details.message !== undefined ? details : {};
        const level = d.level !== undefined ? d.level : '';
        writeLog(`[console ${level}] ${d.message || ''} (${d.sourceId || ''}:${d.lineNumber || ''}) ${wc.getURL()}`);
    });
    wc.on('did-fail-load', (_e, code, desc, url) => writeLog(`[load failed] ${code} ${desc} ${url}`));
    wc.on('render-process-gone', (_e, details) => writeLog(`[renderer gone] ${details.reason} ${wc.getURL()}`));
    wc.on('preload-error', (_e, preloadPath, error) => writeLog(`[preload error] ${preloadPath} ${error}`));
});

process.on('uncaughtException', e => writeLog(`[main error] ${e && e.stack || e}`));

/*
 * Word highlighting (unknown / learning words underlined). The words come
 * from a separate local helper (SinoSensei's highlight_server.py: SudachiPy +
 * the user's word list), described by %LOCALAPPDATA%\memento\highlight.json:
 *   {"enabled": true, "python": "...pythonw.exe", "script": "...py", "port": 8766}
 * No file, or enabled false: no highlighting. The helper is started the
 * first time it's needed and stopped when the overlay quits.
 */
const http = require('http');
const { spawn } = require('child_process');

let highlightConfig = null;
let highlightChild = null;
let highlightStarted = 0;
let highlightFailed = false;

function readHighlightConfig() {
    const file = path.join(configRoot, 'highlight.json');
    try {
        const cfg = JSON.parse(fs.readFileSync(file, 'utf8'));
        if (cfg.enabled === false) {
            writeLog('Highlighting off (highlight.json enabled=false)');
            return null;
        }
        cfg.port = Number(cfg.port) || 8766;
        writeLog(`Highlighting via ${cfg.script} on port ${cfg.port}`);
        return cfg;
    } catch (e) {
        writeLog('Highlighting off (no highlight.json)');
        return null;
    }
}

function postHelper(route, obj, timeout = 5000) {
    return new Promise((resolve, reject) => {
        const body = Buffer.from(JSON.stringify(obj), 'utf8');
        const req = http.request({
            host: '127.0.0.1', port: highlightConfig.port, path: route, method: 'POST',
            headers: { 'Content-Type': 'application/json', 'Content-Length': body.length },
            timeout
        }, res => {
            let data = '';
            res.setEncoding('utf8');
            res.on('data', d => { data += d; });
            res.on('end', () => {
                try {
                    resolve(JSON.parse(data));
                } catch (e) {
                    reject(e);
                }
            });
        });
        req.on('timeout', () => req.destroy(new Error('timeout')));
        req.on('error', reject);
        req.end(body);
    });
}

function startHighlightHelper() {
    highlightStarted = Date.now();
    if (!fs.existsSync(highlightConfig.python) || !fs.existsSync(highlightConfig.script)) {
        writeLog('Highlight helper not found: ' + highlightConfig.python + ' / ' + highlightConfig.script);
        return;
    }
    highlightChild = spawn(highlightConfig.python,
        [highlightConfig.script, '--serve', '--port', String(highlightConfig.port)],
        { cwd: path.dirname(highlightConfig.script), windowsHide: true, stdio: 'ignore' });
    highlightChild.on('error', e => writeLog('Highlight helper failed to start: ' + e.message));
    highlightChild.on('exit', code => {
        writeLog(`Highlight helper exited (${code})`);
        highlightChild = null;
    });
    writeLog('Started the highlight helper');
}

async function highlight(texts) {
    if (!highlightConfig || highlightFailed) {
        return null;
    }
    for (;;) {
        try {
            return (await postHelper('/highlight', { texts })).spans || null;
        } catch (e) {
            /* Not running yet: start it once, then wait up to 30 s for Sudachi to load */
            if (!highlightStarted) {
                startHighlightHelper();
            }
            if (!highlightChild || Date.now() - highlightStarted > 30000) {
                writeLog('Highlighting unavailable: ' + e.message);
                highlightFailed = true;
                return null;
            }
            await new Promise(r => setTimeout(r, 500));
        }
    }
}

ipcMain.handle('highlight', (_event, texts) => highlight(Array.isArray(texts) ? texts.map(String) : []));

/* Phase 3: right-click menu -> {key, word, list: 'known'|'ignore'|null, line} */
ipcMain.handle('mark', async (_event, m) => {
    if (!highlightConfig || highlightFailed || !m || !m.key) {
        return false;
    }
    try {
        const r = await postHelper('/mark', {
            key: String(m.key), word: String(m.word || m.key),
            list: m.list === 'known' || m.list === 'ignore' ? m.list : null, line: String(m.line || '')
        });
        writeLog(`Marked ${m.word} as ${m.list || 'unmarked'}`);
        return !!r.ok;
    } catch (e) {
        writeLog('Mark failed: ' + e.message);
        return false;
    }
});

app.on('will-quit', () => {
    if (highlightChild) {
        highlightChild.kill();
    }
});

function yomitanDir() {
    const packaged = path.join(process.resourcesPath || '', 'yomitan');
    if (fs.existsSync(path.join(packaged, 'manifest.json'))) {
        return packaged;
    }
    return path.join(__dirname, '..', 'yomitan');
}

/* Yomitan's ID is fixed (manifest key, see windows/patch-yomitan.py). Before
 * that it came from the install folder, so each folder had its own data.
 * Settings (chrome.storage) can be carried over by copying their folder: do
 * that once, from the most used old ID. Dictionaries can't (Chromium records
 * the ID inside the database), so they are imported once more. */
const YOMITAN_ID = 'ijackakicchpihljanchkfbindleipce';

function folderSize(dir) {
    let total = 0;
    try {
        for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
            const full = path.join(dir, entry.name);
            total += entry.isDirectory() ? folderSize(full) : fs.statSync(full).size;
        }
    } catch (e) { /* missing */ }
    return total;
}

function adoptOldYomitanSettings() {
    const profile = app.getPath('userData');
    const idb = path.join(profile, 'IndexedDB');
    const settings = path.join(profile, 'Local Extension Settings');
    try {
        if (fs.existsSync(path.join(settings, YOMITAN_ID)) || !fs.existsSync(idb)) {
            return;
        }
        const old = fs.readdirSync(idb)
            .map(name => /^chrome-extension_([a-p]{32})_0\.indexeddb\.leveldb$/.exec(name))
            .filter(m => m && m[1] !== YOMITAN_ID && fs.existsSync(path.join(settings, m[1])))
            .map(m => ({ id: m[1], dir: path.join(idb, m[0]) }))
            .filter(o => folderSize(o.dir) > 1024 * 1024)
            .sort((a, b) => fs.statSync(b.dir).mtimeMs - fs.statSync(a.dir).mtimeMs)[0];
        if (!old) {
            return;
        }
        fs.cpSync(path.join(settings, old.id), path.join(settings, YOMITAN_ID), { recursive: true });
        writeLog(`Copied Yomitan's settings from ${old.id}`);
    } catch (e) {
        writeLog('Could not copy the old Yomitan settings: ' + e.message);
    }
}

/* Resolves once Yomitan's background service worker runs (max 10 s) */
async function waitForYomitanWorker() {
    const start = Date.now();
    while (Date.now() - start < 10000) {
        try {
            const running = session.defaultSession.serviceWorkers.getAllRunning();
            if (Object.values(running).some(w => String(w.scope || w.scriptUrl || '').includes(YOMITAN_ID))) {
                /* Give its script a moment to attach its message listener */
                await new Promise(r => setTimeout(r, 500));
                writeLog(`Yomitan background running after ${Date.now() - start} ms`);
                return;
            }
        } catch (e) {
            writeLog('Could not check the Yomitan worker: ' + e.message);
            return;
        }
        await new Promise(r => setTimeout(r, 100));
    }
    writeLog('Yomitan background not seen running after 10 s; loading the page anyway');
}

async function loadYomitan() {
    const dir = yomitanDir();
    if (!fs.existsSync(path.join(dir, 'manifest.json'))) {
        log('Yomitan not found at ' + dir);
        return null;
    }
    const api = session.defaultSession.extensions || session.defaultSession;
    try {
        const ext = await api.loadExtension(dir, { allowFileAccess: true });
        writeLog(`Yomitan ${ext.version} loaded from ${dir}, id ${ext.id}`);
        return ext;
    } catch (e) {
        log('Could not load Yomitan: ' + e.message);
        return null;
    }
}

/* Light novel reader. While it is open the overlay itself stays hidden, and
 * "popup open" tells Memento so (false = closed from inside the reader). */
const reader = createReader({
    stateFile: path.join(app.getPath('userData'), 'reader.json'),
    postHelper: (...args) => highlightConfig && !highlightFailed ? postHelper(...args) : Promise.reject(new Error('off')),
    writeLog,
    onClosed: () => send({ type: 'popup', open: false }),
    toMemento: message => send({ type: 'noteAdded', ...message })
});

/* Back on top of Memento: after a hide/show (card builder, app switch)
 * Windows can leave the overlay behind Memento's window, so the popup is
 * hidden and clicks go to Memento */
function raiseOverlay() {
    if (!overlay) {
        return;
    }
    overlay.setAlwaysOnTop(false);
    overlay.setAlwaysOnTop(true, 'screen-saver');
    overlay.moveTop();
}

function setIgnore(ignore) {
    if (!overlay || ignoring === ignore) {
        return;
    }
    ignoring = ignore;
    overlay.setIgnoreMouseEvents(ignore, { forward: true });
}

function applyWindow() {
    if (!overlay) {
        return;
    }
    if (windowRect && windowRect.w > 0 && windowRect.h > 0) {
        const b = overlay.getBounds();
        const r = {
            x: Math.round(windowRect.x), y: Math.round(windowRect.y),
            width: Math.round(windowRect.w), height: Math.round(windowRect.h)
        };
        if (b.x !== r.x || b.y !== r.y || b.width !== r.width || b.height !== r.height) {
            overlay.setBounds(r);
            /* Diagnostics for the windowed-mode click bug: did Windows place
             * the window where Memento asked (DPI rounding can differ)? */
            const got = overlay.getBounds();
            const scale = screen.getDisplayMatching(got).scaleFactor;
            writeLog(`Window asked ${r.x},${r.y} ${r.width}x${r.height}, got ` +
                `${got.x},${got.y} ${got.width}x${got.height}, scale ${scale}`);
        }
    }
    if (wantVisible && windowRect) {
        if (!overlay.isVisible()) {
            overlay.showInactive();
            raiseOverlay();
            lastCursor = null;
            /* Re-apply the page's mouse state after being hidden */
            ignoring = null;
            if (popupOpen) {
                /* Left open when Memento hid us (e.g. the card builder) */
                closePopup();
            }
        }
    } else if (overlay.isVisible()) {
        writeLog('Hidden by Memento');
        overlay.hide();
        setIgnore(true);
        /* No reload here: reloading while Yomitan is still finishing an add
         * (the card builder opens right after +) broke later adds. A popup
         * left open is closed when the overlay shows again. */
    }
}

function handleMessage(msg) {
    switch (msg.type) {
    case 'window':
        windowRect = { x: msg.x, y: msg.y, w: msg.w, h: msg.h };
        reader.setWindow(windowRect, !!msg.visible);
        wantVisible = !!msg.visible && !reader.isOpen();
        applyWindow();
        break;
    case 'text':
        if (msg.font === 'reader' && Array.isArray(msg.blocks) && msg.blocks[0]) {
            const was = reader.isOpen();
            reader.message(msg.blocks[0]);
            if (reader.isOpen() !== was) {
                wantVisible = false;
                applyWindow();
                send({ type: 'popup', open: reader.isOpen() });
            }
            break;
        }
        if (Array.isArray(msg.blocks) && msg.blocks.length > 0) {
            subtitleText = typeof msg.font === 'string' && msg.font.length > 0 && !msg.font.startsWith('hidden: ');
        }
        if (typeof msg.font === 'string' && msg.font.startsWith('hidden: ') && msg.font !== lastHiddenWhy) {
            writeLog('Memento: ' + msg.font);
        }
        lastHiddenWhy = msg.font;
        // falls through
    case 'debug':
        if (overlay) {
            overlay.webContents.send('memento', msg);
        }
        break;
    case 'openSettings':
        openSettings();
        break;
    case 'closePopup':
        closePopup();
        break;
    case 'quit':
        app.quit();
        break;
    }
}

function connect() {
    if (!port) {
        return;
    }
    socket = net.createConnection({ host: '127.0.0.1', port }, () => {
        send({ type: 'ready', extension: !!extension, version: extension ? extension.version : '' });
    });
    socket.setEncoding('utf8');
    socket.on('data', chunk => {
        inbuf += chunk;
        let nl;
        while ((nl = inbuf.indexOf('\n')) >= 0) {
            const line = inbuf.slice(0, nl);
            inbuf = inbuf.slice(nl + 1);
            if (!line.trim()) {
                continue;
            }
            try {
                handleMessage(JSON.parse(line));
            } catch (e) {
                /* ignore malformed lines */
            }
        }
    });
    /* Memento closed or crashed: nothing left to overlay */
    socket.on('close', () => app.quit());
    socket.on('error', () => app.quit());
}

function openSettings() {
    if (!extension) {
        return;
    }
    if (settingsWindow && !settingsWindow.isDestroyed()) {
        settingsWindow.show();
        settingsWindow.focus();
        return;
    }
    settingsWindow = new BrowserWindow({
        width: 1100,
        height: 850,
        title: 'Yomitan Settings',
        autoHideMenuBar: true,
        backgroundColor: '#1e1e1e',
        webPreferences: { contextIsolation: true }
    });
    settingsWindow.removeMenu();
    settingsWindow.loadURL(`chrome-extension://${extension.id}/settings.html`);
    settingsWindow.on('closed', () => { settingsWindow = null; });
    /* Electron sometimes leaves this window blank until it is resized
     * (GSM's overlay does the same nudge): force a repaint */
    const repaint = () => {
        if (!settingsWindow || settingsWindow.isDestroyed()) {
            return;
        }
        const [w, h] = settingsWindow.getSize();
        settingsWindow.setSize(w + 1, h);
        settingsWindow.setSize(w, h);
        settingsWindow.webContents.invalidate();
    };
    settingsWindow.webContents.on('did-finish-load', () => setTimeout(repaint, 300));
    setTimeout(repaint, 800);
    setTimeout(repaint, 2000);
}

/* Notes Yomitan adds go to AnkiConnect over HTTP. Watching the request lets
 * Memento add the audio and picture to exactly that note afterwards. */
const pendingNotes = new Map();

function readBody(details) {
    if (!details.uploadData) {
        return null;
    }
    try {
        const text = details.uploadData
            .map(part => part.bytes ? Buffer.from(part.bytes).toString('utf8') : '')
            .join('');
        return JSON.parse(text);
    } catch (e) {
        return null;
    }
}

function addedNotes(body) {
    if (!body || typeof body !== 'object') {
        return [];
    }
    const params = body.params || {};
    if (body.action === 'addNote' && params.note) {
        return [params.note];
    }
    if (body.action === 'addNotes' && Array.isArray(params.notes)) {
        return params.notes;
    }
    if (body.action === 'multi' && Array.isArray(params.actions)) {
        return params.actions.flatMap(addedNotes);
    }
    return [];
}

/* Answers held addNote requests with a made-up note id, so Yomitan shows
 * the card as added. Only reached through the redirect below, which passes
 * the request's AnkiConnect API version: up to version 4 AnkiConnect answers
 * with the bare result (Yomitan asks for version 2 and reads any object with
 * an "error" key as a failure), from version 5 with {result, error}. */
let heldPort = 0;
let heldId = Date.now();
const heldServer = http.createServer((req, res) => {
    req.on('data', () => { });
    req.on('end', () => {
        const headers = {
            'Content-Type': 'application/json',
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Headers': '*',
            'Access-Control-Allow-Methods': 'POST, GET, OPTIONS'
        };
        if (req.method === 'OPTIONS') {
            res.writeHead(204, headers);
            res.end();
            return;
        }
        const version = Number(new URL(req.url, 'http://127.0.0.1').searchParams.get('v')) || 0;
        const id = ++heldId;
        res.writeHead(200, headers);
        res.end(JSON.stringify(version >= 5 ? { result: id, error: null } : id));
    });
});
heldServer.on('error', e => {
    heldPort = 0;
    writeLog('Hold server failed: ' + e.message);
});
heldServer.listen(0, '127.0.0.1', () => {
    heldPort = heldServer.address().port;
});

function watchAnki() {
    const filter = { urls: ['http://*/*', 'https://*/*'] };
    session.defaultSession.webRequest.onBeforeRequest(filter, (details, callback) => {
        if (!/127\.0\.0\.1:8765|localhost:8765/.test(details.url)) {
            writeLog('Request ' + details.method + ' ' + details.url.slice(0, 120));
        }
        if (details.method === 'POST' && /127\.0\.0\.1:8765|localhost:8765/.test(details.url)) {
            const body = readBody(details);
            if (body && body.action && body.action !== 'version') {
                writeLog('AnkiConnect ' + body.action);
            }
            const notes = addedNotes(body);
            if (notes.length > 0) {
                /* One card from subtitles: hold it for Memento's review */
                const hold = subtitleText && !reader.isOpen() && heldPort > 0 && socket && !socket.destroyed &&
                             body.action === 'addNote' && notes.length === 1;
                pendingNotes.set(details.id, { time: Date.now(), notes, held: hold });
                if (hold) {
                    writeLog('Card held for review');
                    const version = Number(body.version) || 0;
                    callback({ redirectURL: 'http://127.0.0.1:' + heldPort + '/held?v=' + version });
                    return;
                }
            }
        }
        callback({});
    });
    session.defaultSession.webRequest.onCompleted(filter, details => {
        const pending = pendingNotes.get(details.id);
        if (!pending) {
            return;
        }
        pendingNotes.delete(details.id);
        writeLog('AnkiConnect addNote finished, HTTP ' + details.statusCode);
        if (details.statusCode !== 200) {
            return;
        }
        const note = pending.notes[pending.notes.length - 1];
        writeLog('Yomitan added a note');
        /* Highlighting: the mined word counts as learning straight away */
        if (highlightConfig && !highlightFailed) {
            for (const n of pending.notes) {
                postHelper('/mined', { model: n.modelName || '', fields: n.fields || {} }).then(r => {
                    if (r && r.word) {
                        writeLog(`Highlighting: ${r.word} is now learning`);
                        if (overlay) {
                            overlay.webContents.send('memento', { type: 'rehighlight' });
                        }
                    }
                }).catch(e => writeLog('Mined word not sent: ' + e.message));
            }
        }
        const message = {
            type: 'noteAdded',
            time: pending.time,
            deck: note.deckName || '',
            model: note.modelName || '',
            fields: note.fields || {}
        };
        /* From a book: the picture is its page, not the video */
        if (reader.isOpen()) {
            reader.card(note, pending.time);
            return;
        }
        if (pending.held) {
            message.held = true;
            message.note = note;
        }
        send(message);
    });
    session.defaultSession.webRequest.onErrorOccurred(filter, details => {
        writeLog('Request failed: ' + details.error + ' ' + details.url.slice(0, 120));
        if (pendingNotes.has(details.id)) {
            writeLog('AnkiConnect addNote failed: ' + details.error);
        }
        pendingNotes.delete(details.id);
    });
}

/* Click-through except over the text and the popup. The page decides what
 * is under the cursor; the cursor position comes from here so it also
 * works while the window ignores the mouse. */
function pollCursor() {
    if (!overlay || !overlay.isVisible() || !windowRect) {
        return;
    }
    const p = screen.getCursorScreenPoint();
    const b = overlay.getBounds();
    const x = p.x - b.x;
    const y = p.y - b.y;
    const inside = x >= 0 && y >= 0 && x < b.width && y < b.height;
    const key = inside ? x + ',' + y : 'out';
    if (key === lastCursor) {
        return;
    }
    lastCursor = key;
    overlay.webContents.send('cursor', inside ? { x, y } : null);
}

function createOverlay() {
    overlay = new BrowserWindow({
        width: 800,
        height: 600,
        show: false,
        frame: false,
        transparent: true,
        backgroundColor: '#00000000',
        hasShadow: false,
        resizable: false,
        movable: false,
        minimizable: false,
        maximizable: false,
        fullscreenable: false,
        skipTaskbar: true,
        focusable: false,
        alwaysOnTop: true,
        title: 'Memento Yomitan Overlay',
        webPreferences: {
            preload: path.join(__dirname, 'preload.js'),
            contextIsolation: true,
            nodeIntegration: false,
            backgroundThrottling: false
        }
    });
    overlay.setIgnoreMouseEvents(true, { forward: true });
    overlay.setAlwaysOnTop(true, 'screen-saver');
    /* Yomitan's page script asks the background once whether it is ready;
     * if the background isn't listening yet that fails and the page never
     * scans (the later "ready" broadcast needs chrome.tabs, which Electron
     * lacks). Slower machines lost this race, so: wait for the worker,
     * and reload the page if the failure still shows up. */
    let readyRetries = 0;
    overlay.webContents.on('console-message', (details) => {
        const msg = details && details.message !== undefined ? String(details.message) : '';
        if (msg.includes('Receiving end does not exist') && readyRetries < 5) {
            ++readyRetries;
            writeLog(`Yomitan background wasn't ready for the overlay page: reload ${readyRetries}`);
            setTimeout(() => { if (overlay) overlay.webContents.reload(); }, 1000);
        }
    });
    waitForYomitanWorker().then(() => {
        if (overlay) overlay.loadFile(path.join(__dirname, 'index.html'));
    });
    overlay.webContents.on('input-event', (event, input) => {
        if (input.type === 'mouseDown' || input.type === 'mouseUp') {
            const p = screen.getCursorScreenPoint();
            const b = overlay.getBounds();
            writeLog(`Overlay got ${input.type} ${input.button || ''} at page ${input.x},${input.y}; ` +
                `cursor ${p.x - b.x},${p.y - b.y} in window ${b.x},${b.y} ${b.width}x${b.height}`);
        }
    });
    overlay.webContents.on('did-finish-load', () => {
        lastCursor = '';
        if (popupOpen) {
            send({ type: 'popup', open: false });
        }
        popupOpen = false;
        ignoring = true;
        overlay.setIgnoreMouseEvents(true, { forward: true });
    });
    overlay.on('closed', () => { overlay = null; });
}

ipcMain.on('state', (_event, state) => {
    setIgnore(!state.interactive);
    /* on: over the text; popup: over something else of ours (the popup) */
    send({ type: 'hover', on: !!state.overText, popup: !!state.interactive && !state.overText });
});

ipcMain.on('log', (_event, message) => writeLog(`[page] ${message}`));

/* A fresh page (first load or after a reload) needs the text again */
ipcMain.on('loaded', () => send({ type: 'resend' }));

/* Close Yomitan's popup: a click on an empty spot of the page closes it the
 * way clicking elsewhere does; if it is still open, reload the page. */
function closePopup() {
    if (!overlay || !popupOpen) {
        return;
    }
    writeLog('Memento asked to close the popup');
    const wc = overlay.webContents;
    wc.sendInputEvent({ type: 'mouseDown', x: 0, y: 0, button: 'left', clickCount: 1 });
    wc.sendInputEvent({ type: 'mouseUp', x: 0, y: 0, button: 'left', clickCount: 1 });
    setTimeout(() => {
        if (overlay && popupOpen) {
            writeLog('Popup still open: reloading the page');
            overlay.webContents.reload();
        }
    }, 350);
}

ipcMain.on('popup', (_event, open) => {
    if (open && !popupOpen) {
        raiseOverlay();
    }
    const closed = popupOpen && !open;
    popupOpen = !!open;
    send({ type: 'popup', open: popupOpen });
    if (closed) {
        repaintOverlay();
    }
});

/* Laptop fix (Intel graphics): after the popup closes, the transparent
 * window could keep showing its last frame, so a closed popup stayed on
 * screen and clicks on it fell through. Force a redraw, and nudge the
 * window size by 1 px and back so Windows recomposites it. */
function repaintOverlay() {
    if (!overlay || !overlay.isVisible()) {
        return;
    }
    overlay.webContents.invalidate();
    const b = overlay.getBounds();
    overlay.setBounds({ x: b.x, y: b.y, width: b.width, height: b.height + 1 });
    setTimeout(() => {
        if (!overlay) {
            return;
        }
        overlay.setBounds(b);
        overlay.webContents.invalidate();
        writeLog('Repainted overlay after popup closed');
    }, 50);
}

app.whenReady().then(async () => {
    writeLog(`Overlay start, Electron ${process.versions.electron}, port ${port}`);
    highlightConfig = readHighlightConfig();
    /* Start the helper now, not at the first subtitle: Memento also asks it
     * for the known % of manga volumes and the pause screen */
    if (highlightConfig) {
        highlight([]).then(r => writeLog(r ? 'Highlight helper ready' : 'Highlight helper not available'));
    }
    /* Yomitan's background (service worker) console */
    try {
        session.defaultSession.serviceWorkers.on('console-message', (_e, d) => {
            writeLog(`[worker] ${d.message} (${d.sourceUrl || ''}:${d.lineNumber || ''})`);
        });
    } catch (e) { /* older API */ }
    watchAnki();
    /* Chromium keeps the extension's background script cached across runs
     * (same version number = same cache), so a patched Yomitan file would
     * be ignored. Drop that cache before loading; Yomitan's own data
     * (dictionaries, settings) is in other storage and stays. */
    try {
        await session.defaultSession.clearStorageData({ storages: ['serviceworkers', 'cachestorage'] });
        await session.defaultSession.clearCodeCaches({});
    } catch (e) {
        writeLog('Could not clear the script cache: ' + e.message);
    }
    adoptOldYomitanSettings();
    extension = await loadYomitan();
    if (extension && extension.id !== YOMITAN_ID) {
        writeLog(`Yomitan ID is ${extension.id}, not the fixed one: its data depends on the install folder`);
    }
    createOverlay();
    connect();
    setInterval(pollCursor, 30);
    /* For testing without Memento */
    if (process.argv.includes('--open-settings')) {
        setTimeout(openSettings, 1500);
    }
});

/* Only Memento decides when this ends */
app.on('window-all-closed', () => {});
