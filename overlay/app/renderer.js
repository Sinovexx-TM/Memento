/* Overlay page: draws Memento's text invisibly for Yomitan and reports what
 * is under the cursor (layoutBlock and fontSizeFor come from layout.js). */
'use strict';

const textRoot = document.getElementById('text-root');
const bridge = window.overlayBridge;

let fontFamily = '';
let lastState = '';
let popupOpen = false;
let cursor = null;

/* Glyph widths at font size 1, per font, measured once */
const measureCanvas = document.createElement('canvas').getContext('2d');
const advanceCache = new Map();

function advanceOf(ch) {
    const key = fontFamily + '\u0000' + ch;
    let value = advanceCache.get(key);
    if (value === undefined) {
        measureCanvas.font = `100px ${fontFamily ? `"${fontFamily}", ` : ''}sans-serif`;
        value = measureCanvas.measureText(ch).width / 100;
        advanceCache.set(key, value);
    }
    return value;
}

/* Text of the blocks shown now, to tell "same text, moved" from "new text" */
let shownSignature = '';

function signatureOf(layouts) {
    return JSON.stringify(layouts.map(l => [l.vertical, l.lines.map(line => line.chars.map(c => c.ch).join(''))]));
}

function placeBlock(div, layout) {
    div.className = 'ov-block' + (layout.vertical ? ' vertical' : '');
    div.style.left = layout.left + 'px';
    div.style.top = layout.top + 'px';
    div.style.width = layout.width + 'px';
    div.style.height = layout.height + 'px';
    div.style.fontFamily = fontFamily ? `"${fontFamily}", sans-serif` : '';
}

function placeLine(lineDiv, line) {
    lineDiv.style.marginBlockStart = line.marginBlock + 'px';
    lineDiv.style.blockSize = line.blockSize + 'px';
    lineDiv.style.lineHeight = line.blockSize + 'px';
}

function placeChar(span, c, line, vertical) {
    span.style.marginInlineStart = c.marginInline + 'px';
    span.style.inlineSize = c.inlineSize + 'px';
    span.style.fontSize = fontSizeFor(
        c.inlineSize, line.blockSize, vertical ? 1 : advanceOf(c.ch), vertical) + 'px';
}

function render(blocks) {
    const layouts = (blocks || []).map(layoutBlock).filter(l => l !== null);
    const signature = signatureOf(layouts) + fontFamily;

    /* Same text that only moved (controls showing, zoom, pan): move the
     * existing nodes so Yomitan keeps its selection and popup */
    if (signature === shownSignature && textRoot.children.length === layouts.length) {
        layouts.forEach((layout, b) => {
            const div = textRoot.children[b];
            placeBlock(div, layout);
            layout.lines.forEach((line, i) => {
                const lineDiv = div.children[i];
                placeLine(lineDiv, line);
                line.chars.forEach((c, k) => placeChar(lineDiv.children[k], c, line, layout.vertical));
            });
        });
        drawUnderlines();
        updateState();
        return;
    }

    const fragment = document.createDocumentFragment();
    for (const layout of layouts) {
        const div = document.createElement('div');
        placeBlock(div, layout);
        for (const line of layout.lines) {
            const lineDiv = document.createElement('div');
            lineDiv.className = 'ov-line';
            placeLine(lineDiv, line);
            for (const c of line.chars) {
                const span = document.createElement('span');
                span.className = 'ov-char';
                span.textContent = c.ch;
                placeChar(span, c, line, layout.vertical);
                lineDiv.appendChild(span);
            }
            div.appendChild(lineDiv);
        }
        fragment.appendChild(div);
    }
    closeMenu();
    textRoot.replaceChildren(fragment);
    underlineLayer.replaceChildren();
    shownSignature = signature;
    shownLayouts = layouts;
    requestHighlight(layouts, signature);
    bridge.log(`text: ${layouts.length} block(s) "${layouts.map(l => l.lines.map(x => x.chars.map(c => c.ch).join('')).join('/')).join(' | ').slice(0, 80)}"`);
    updateState();
}

/* Word highlighting: each block's text (all its lines, so a word split over
 * two subtitle rows is still one word) goes to the helper; the answer marks
 * characters with hl-unknown / hl-learning (underlines, see index.html) and
 * keeps the word on each character (span.hlWord) for the right-click menu.
 * An answer for text that is no longer shown is dropped. */
let shownLayouts = [];

/* Anime only for now (user, 2026-12-02): Memento sends subtitles with the
 * subtitle font's name and manga pages with an empty font, so no font = manga
 * = no underlines and no Known/Ignore menu. */
function highlightWanted() {
    return fontFamily !== '' && !fontFamily.startsWith('hidden: ');
}

function requestHighlight(layouts, signature) {
    if (!bridge.highlight || layouts.length === 0 || !highlightWanted()) {
        return;
    }
    const blockChars = layouts.map(l => l.lines.flatMap(line => line.chars.map(c => c.ch)));
    bridge.highlight(blockChars.map(chars => chars.join(''))).then(result => {
        if (!Array.isArray(result) || signature !== shownSignature) {
            return;
        }
        blockChars.forEach((chars, b) => {
            const words = (result[b] || []).map(([, , status, key, word], i) =>
                ({ status, key, word, block: b, index: i, line: chars.join('') }));
            const marks = charMarks(chars, result[b]);
            const spans = textRoot.children[b] ? textRoot.children[b].querySelectorAll('.ov-char') : [];
            spans.forEach((span, k) => {
                const w = marks[k] >= 0 ? words[marks[k]] : null;
                span.hlWord = w;
                span.classList.toggle('hl-unknown', !!w && w.status === 'unknown');
                span.classList.toggle('hl-learning', !!w && w.status === 'learning');
            });
        });
        drawUnderlines();
    }).catch(e => bridge.log('highlight failed: ' + e));
}

/*
 * The underlines, as in the concept art (design folder): ONE line per word
 * and row, drawn as a CSS border on its own element in a layer above the
 * text, so the dashes of a learning word are spaced evenly by the browser
 * (per-character pieces never lined up). Solid red = unknown, dashed amber =
 * learning, about a tenth of the row thick. Redrawn when the text moves.
 */
const underlineLayer = document.getElementById('hl-layer');

function drawUnderlines() {
    const fragment = document.createDocumentFragment();
    for (const div of textRoot.children) {
        const vertical = div.classList.contains('vertical');
        for (const lineDiv of div.children) {
            let run = null;
            const flush = () => {
                if (!run) {
                    return;
                }
                const u = document.createElement('div');
                u.className = 'hl-line ' + (run.status === 'unknown' ? 'hl-line-unknown' : 'hl-line-learning');
                const rowSize = vertical ? run.right - run.left : run.bottom - run.top;
                const t = Math.max(3, Math.round(rowSize * 0.1));
                u.style.setProperty('--t', t + 'px');
                if (vertical) {
                    u.classList.add('vertical');
                    u.style.left = (run.right - t) + 'px';
                    u.style.top = run.top + 'px';
                    u.style.height = (run.bottom - run.top) + 'px';
                } else {
                    u.style.left = run.left + 'px';
                    u.style.top = (run.bottom - t) + 'px';
                    u.style.width = (run.right - run.left) + 'px';
                }
                fragment.appendChild(u);
                run = null;
            };
            for (const span of lineDiv.children) {
                const w = span.hlWord;
                const status = w && (w.status === 'unknown' || w.status === 'learning') ? w.status : null;
                if (!status || !run || run.word !== w) {
                    flush();
                }
                if (!status) {
                    continue;
                }
                const r = span.getBoundingClientRect();
                if (!run) {
                    run = { word: w, status, left: r.left, top: r.top, right: r.right, bottom: r.bottom };
                } else {
                    run.left = Math.min(run.left, r.left);
                    run.top = Math.min(run.top, r.top);
                    run.right = Math.max(run.right, r.right);
                    run.bottom = Math.max(run.bottom, r.bottom);
                }
            }
            flush();
        }
    }
    underlineLayer.replaceChildren(fragment);
}

/*
 * Phase 3: right-click a red word (or a word marked earlier) -> a small menu
 * with Known / Ignore (or Unmark). It sits to the left of Yomitan's popup,
 * bottom edges lined up (placeMenu in layout.js), and never closes the popup:
 * clicks on the menu are stopped before Yomitan's own listeners see them
 * (Yomitan clears its popup on any left mousedown on the page). Closes on a
 * second right-click, on a left click elsewhere, when the cursor stays away
 * from word + menu + popup for 400 ms, or when the text changes.
 */
const menu = document.getElementById('hl-menu');
let menuWord = null;            /* the hlWord the menu is for */
let menuAwaySince = 0;
const MENU_KEEP_MARGIN = 30;
const MENU_AWAY_MS = 400;

const MENU_ACTIONS = {
    unknown: [['known', '✓ Known'], ['ignore', '⊘ Ignore']],
    marked: [['unmark', 'Unmark (known)'], ['ignore', '⊘ Ignore']],
    ignored: [['unmark', 'Unmark (ignored)'], ['known', '✓ Known']]
};

function menuWordSpans() {
    if (!menuWord) {
        return [];
    }
    const div = textRoot.children[menuWord.block];
    return div ? [...div.querySelectorAll('.ov-char')].filter(s => s.hlWord &&
        s.hlWord.index === menuWord.index && s.hlWord.key === menuWord.key) : [];
}

function unionRect(rects) {
    if (rects.length === 0) {
        return null;
    }
    return {
        left: Math.min(...rects.map(r => r.left)),
        top: Math.min(...rects.map(r => r.top)),
        right: Math.max(...rects.map(r => r.right)),
        bottom: Math.max(...rects.map(r => r.bottom))
    };
}

function positionMenu() {
    if (!menuWord) {
        return;
    }
    const word = unionRect(menuWordSpans().map(s => s.getBoundingClientRect()));
    if (!word) {
        closeMenu();
        return;
    }
    const pos = placeMenu(visiblePopupRect(), word, menu.offsetWidth, menu.offsetHeight,
        window.innerWidth, window.innerHeight);
    menu.style.left = Math.round(pos.left) + 'px';
    menu.style.top = Math.round(pos.top) + 'px';
}

function openMenu(word) {
    const actions = MENU_ACTIONS[word.status];
    if (!actions) {
        return;
    }
    menuWord = word;
    menuAwaySince = 0;
    const title = document.createElement('div');
    title.className = 'hl-menu-word';
    title.textContent = word.word;
    const row = document.createElement('div');
    row.className = 'hl-menu-row';
    for (const [act, label] of actions) {
        const button = document.createElement('div');
        button.className = 'hl-menu-button hl-act-' + act;
        button.dataset.act = act;
        button.textContent = label;
        row.appendChild(button);
    }
    menu.replaceChildren(title, row);
    menu.style.display = 'block';
    positionMenu();
    bridge.log(`menu: ${word.word} (${word.status})`);
    updateState();
}

function closeMenu() {
    if (menuWord) {
        menuWord = null;
        menu.style.display = 'none';
        menu.replaceChildren();
        updateState();
    }
}

function inMenuKeepZone(x, y) {
    if (!menuWord) {
        return false;
    }
    const rects = menuWordSpans().map(s => s.getBoundingClientRect());
    rects.push(menu.getBoundingClientRect());
    const p = visiblePopupRect();
    if (p) {
        rects.push(p);
    }
    const u = unionRect(rects);
    return !!u && x >= u.left - MENU_KEEP_MARGIN && x <= u.right + MENU_KEEP_MARGIN &&
        y >= u.top - MENU_KEEP_MARGIN && y <= u.bottom + MENU_KEEP_MARGIN;
}

async function doMenuAction(act) {
    const word = menuWord;
    closeMenu();
    if (!word || !bridge.mark) {
        return;
    }
    const list = act === 'unmark' ? null : act;
    const ok = await bridge.mark({ key: word.key, word: word.word, list, line: word.line });
    if (ok) {
        requestHighlight(shownLayouts, shownSignature);
    }
}

function inMenu(target) {
    return !!(target && target.closest && target.closest('#hl-menu'));
}

/* Diagnostics for clicks that don't reach the popup or the menu: what the
 * page thinks was clicked, against where the popup and menu are */
function rectText(r) {
    return r ? `${Math.round(r.left)},${Math.round(r.top)}-${Math.round(r.right)},${Math.round(r.bottom)}` : 'none';
}
window.addEventListener('mousedown', e => {
    const t = e.target;
    const what = !t ? '?' : inMenu(t) ? 'menu' + (t.dataset && t.dataset.act ? ':' + t.dataset.act : '') :
        t.closest && t.closest('.ov-char') ? 'text' : (t.tagName || '?').toLowerCase() + (t.id ? '#' + t.id : '');
    bridge.log(`click ${e.button} at ${e.clientX},${e.clientY} on ${what}; popup ${rectText(visiblePopupRect())}` +
        `; menu ${menuWord ? rectText(menu.getBoundingClientRect()) : 'closed'}` +
        `; window ${window.innerWidth}x${window.innerHeight} dpr ${window.devicePixelRatio}`);
}, true);

/* Registered on window before Yomitan's content script (it loads at
 * document_idle), so stopImmediatePropagation keeps menu clicks from it */
const MENU_EVENTS = ['pointerover', 'pointerdown', 'pointermove', 'pointerup', 'pointerout',
    'mousedown', 'mouseup', 'mousemove', 'click', 'auxclick', 'dblclick', 'contextmenu'];
for (const type of MENU_EVENTS) {
    window.addEventListener(type, e => {
        if (type === 'contextmenu') {
            e.preventDefault();
            if (menuWord) {
                closeMenu();
            } else {
                const ch = e.target && e.target.closest ? e.target.closest('.ov-char') : null;
                if (ch && ch.hlWord) {
                    openMenu(ch.hlWord);
                }
            }
            if (inMenu(e.target)) {
                e.stopImmediatePropagation();
            }
            return;
        }
        if (inMenu(e.target)) {
            e.preventDefault();
            e.stopImmediatePropagation();
            if (type === 'click' && e.button === 0) {
                const button = e.target.closest('[data-act]');
                if (button) {
                    doMenuAction(button.dataset.act);
                }
            }
        } else if (type === 'mousedown' && e.button === 0 && menuWord) {
            closeMenu();
        }
    }, true);
}

/* The popup can appear, move or resize after the menu opened */
setInterval(() => {
    if (!menuWord) {
        return;
    }
    if (menuAwaySince && Date.now() - menuAwaySince > MENU_AWAY_MS) {
        closeMenu();
        return;
    }
    positionMenu();
}, 120);

function ours(el) {
    return el === textRoot || el === document.body || el === document.documentElement;
}

/* Rect of the subtitle block the cursor was last on (for the bridge below) */
let lastBlockRect = null;

/* Touchpad fix: while the popup is open, the space between the subtitle
 * block and the popup (plus a margin) counts as the popup, so a slow cursor
 * crossing the gap doesn't let Memento's 400 ms leave timer close it. */
const BRIDGE_MARGIN = 30;

function visiblePopupRect() {
    for (const frame of popupFrames()) {
        const style = getComputedStyle(frame);
        if (style.visibility === 'hidden' || style.display === 'none') {
            continue;
        }
        const rect = frame.getBoundingClientRect();
        if (rect.width > 0 && rect.height > 0) {
            return rect;
        }
    }
    return null;
}

function inBridge(x, y) {
    if (inMenuKeepZone(x, y)) {
        return true;
    }
    if (!popupOpen) {
        return false;
    }
    const p = visiblePopupRect();
    if (!p) {
        return false;
    }
    const b = lastBlockRect || p;
    const left = Math.min(p.left, b.left) - BRIDGE_MARGIN;
    const right = Math.max(p.right, b.right) + BRIDGE_MARGIN;
    const top = Math.min(p.top, b.top) - BRIDGE_MARGIN;
    const bottom = Math.max(p.bottom, b.bottom) + BRIDGE_MARGIN;
    return x >= left && x <= right && y >= top && y <= bottom;
}

function updateState() {
    let interactive = false;
    let overText = false;
    let bridged = false;
    if (cursor) {
        const el = document.elementFromPoint(cursor.x, cursor.y);
        if (el && !ours(el)) {
            interactive = true;
            const block = el.closest ? el.closest('.ov-block') : null;
            overText = !!block;
            if (block) {
                lastBlockRect = block.getBoundingClientRect();
            }
        } else if (inBridge(cursor.x, cursor.y)) {
            interactive = true;
            bridged = true;
        }
    }
    if (menuWord) {
        const near = !!cursor && inMenuKeepZone(cursor.x, cursor.y);
        if (near) {
            menuAwaySince = 0;
        } else if (!menuAwaySince) {
            menuAwaySince = Date.now();
        }
    }
    const key = interactive + ',' + overText + ',' + bridged;
    if (key !== lastState) {
        lastState = key;
        bridge.log(`cursor: interactive=${interactive} overText=${overText}` +
            (bridged ? ' (gap to popup)' : '') +
            (cursor ? ` at ${Math.round(cursor.x)},${Math.round(cursor.y)}` : ''));
        bridge.state({ interactive, overText });
    }
}

/* Yomitan's popup is an iframe it adds to this page */
/* Yomitan's popup frames: in the page, or inside the (open) shadow root of
 * a container element when Yomitan's "shadow DOM" option is on */
function popupFrames() {
    const frames = [...document.querySelectorAll('iframe.yomitan-popup')];
    for (const host of document.querySelectorAll('body > *, html > *')) {
        if (host.shadowRoot) {
            frames.push(...host.shadowRoot.querySelectorAll('iframe.yomitan-popup'));
        }
    }
    return frames;
}

function popupVisible() {
    for (const frame of popupFrames()) {
        const style = getComputedStyle(frame);
        if (style.visibility === 'hidden' || style.display === 'none') {
            continue;
        }
        const rect = frame.getBoundingClientRect();
        if (rect.width > 0 && rect.height > 0) {
            return true;
        }
    }
    return false;
}

setInterval(() => {
    const open = popupVisible();
    if (open !== popupOpen) {
        popupOpen = open;
        bridge.log(`popup: ${open ? 'open' : 'closed'}`);
        bridge.popup(open);
    }
}, 120);

bridge.onCursor(point => {
    cursor = point;
    updateState();
});

bridge.onMemento(msg => {
    if (msg.type === 'text') {
        fontFamily = msg.font || '';
        render(msg.blocks);
    } else if (msg.type === 'rehighlight') {
        requestHighlight(shownLayouts, shownSignature);
    } else if (msg.type === 'debug') {
        document.body.classList.toggle('debug', !!msg.on);
    }
});

bridge.loaded();
