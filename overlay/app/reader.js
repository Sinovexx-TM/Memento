/*
 * Light novel reader page. One spine file ("section") is laid out at a time
 * in CSS columns the size of the page, so a page turn is a shift of the flow.
 * The place is kept as section + characters into it, which survives a change
 * of text size, direction or window size.
 */
'use strict';

const bridge = window.readerBridge;
const $ = id => document.getElementById(id);
const flow = $('flow');
const page = $('page');

/* Same as Manga.js: letters, digits, kana, kanji and ー count */
const NOT_COUNTED = /[\s!-\/:-@\[-`{-~\u00a0-\u00bf\u2000-\u206f\u2190-\u21ff\u2460-\u24ff\u2500-\u27bf\u3000-\u3004\u3008-\u303f\u30fb\uff01-\uff0f\uff1a-\uff20\uff3b-\uff40\uff5b-\uff65\ufe30-\ufe4f]/g;
const countChars = text => text.replace(NOT_COUNTED, '').length;
const BLOCKS = 'p,div,h1,h2,h3,h4,h5,h6,li,blockquote,section,td,dt,dd';
const TOP = 54, BOTTOM = 40, GAP = 40;
const THEMES = ['dark', 'sepia', 'white'];

let state = { size: 30, theme: 'dark', books: {} };
let book = null;        /* {key, title, vertical, sections, toc, total} */
let section = 0;
let pageNo = 0;
let pages = 1;
let anchor = 0;         /* characters into the section at the page's start */
let step = 0;           /* px from one page to the next */
let nodes = [];         /* [{node, start}] text nodes with the count before them */
let blocks = [];        /* [{text, parts: [{node, start}], spans}] */
let loading = 0;
let images = [];

const vertical = () => book ? place().vertical ?? book.vertical : true;
const place = () => state.books[book.key] ??= { section: 0, offset: 0 };

function toast(text) {
    $('toast').textContent = text;
    $('toast').style.display = 'block';
    clearTimeout(toast.timer);
    toast.timer = setTimeout(() => { $('toast').style.display = 'none'; }, 3500);
}

/* --- Opening a book --- */

/* Characters before the element with this id (chapters inside one file) */
function countBefore(body, id) {
    const target = id && [...body.querySelectorAll('[id]')].find(e => e.id === id);
    if (!target) {
        return 0;
    }
    let count = 0;
    const walker = body.ownerDocument.createTreeWalker(body, NodeFilter.SHOW_TEXT);
    while (walker.nextNode()) {
        const node = walker.currentNode;
        if (!(target.compareDocumentPosition(node) & Node.DOCUMENT_POSITION_PRECEDING)) {
            break;
        }
        if (!node.parentElement.closest('rt,rp,script,style')) {
            count += countChars(node.data);
        }
    }
    return count;
}

const chapterNow = () => book.toc.filter(t => t.section < section || (t.section === section && t.offset <= anchor)).pop();

function resolve(base, href) {
    const parts = (base.includes('/') ? base.slice(0, base.lastIndexOf('/') + 1) : '').split('/').filter(Boolean);
    for (const part of decodeURIComponent(href.split('#')[0]).split('/')) {
        if (part === '..') {
            parts.pop();
        } else if (part && part !== '.') {
            parts.push(part);
        }
    }
    return parts.join('/');
}

async function text(name) {
    const data = await bridge.read(name);
    return data ? new TextDecoder().decode(data) : '';
}

const xml = source => new DOMParser().parseFromString(source, 'application/xml');

function html(source) {
    const doc = new DOMParser().parseFromString(source, 'application/xhtml+xml');
    return doc.querySelector('parsererror') ? new DOMParser().parseFromString(source, 'text/html') : doc;
}

const named = (root, name) => [...root.getElementsByTagNameNS('*', name)];

function textOf(root) {
    const copy = root.cloneNode(true);
    copy.querySelectorAll('rt,rp,script,style').forEach(e => e.remove());
    return copy.textContent;
}

/* Only what matters for reading is kept from the book's own styles */
const KEEP = /^(text-align|text-indent|font-weight|font-style|text-combine-upright|text-emphasis(-style|-position)?|text-orientation|margin-inline-start|padding-inline-start)$/;

function bookStyles(sources) {
    const out = [];
    for (const source of sources) {
        const sheet = new CSSStyleSheet();
        sheet.replaceSync(source.replace(/@(import|charset)[^;]*;/g, '').replace(/@namespace[^;]*;/g, '')
            .replace(/-epub-text-combine[\w-]*\s*:\s*[^;}]+/g, 'text-combine-upright: all')
            .replace(/-webkit-text-combine\s*:\s*[^;}]+/g, 'text-combine-upright: all')
            .replace(/-epub-text-emphasis/g, 'text-emphasis'));
        for (const rule of sheet.cssRules) {
            if (!(rule instanceof CSSStyleRule) || /\b(html|body|rt|ruby)\b/.test(rule.selectorText)) {
                continue;
            }
            const kept = [...rule.style].filter(p => KEEP.test(p) && !/^-/.test(rule.style.getPropertyValue(p))).map(p => `${p}:${rule.style.getPropertyValue(p)}`);
            if (kept.length > 0) {
                out.push(rule.selectorText.split(',').map(s => '#flow ' + s.trim()).join(',') + `{${kept.join(';')}}`);
            }
        }
    }
    const sheet = new CSSStyleSheet();
    sheet.replaceSync(out.join('\n'));
    document.adoptedStyleSheets = [sheet];
}

async function openBook(entry) {
    const token = ++loading;
    const opened = await bridge.open(entry.id);
    if (opened.error) {
        toast(opened.error);
        return;
    }
    const opfName = named(xml(await text('META-INF/container.xml')), 'rootfile')[0]?.getAttribute('full-path');
    if (!opfName) {
        toast('This EPUB has no contents file');
        return;
    }
    const opf = xml(await text(opfName));
    const items = new Map(named(opf, 'item').map(i => [i.getAttribute('id'), {
        name: resolve(opfName, i.getAttribute('href') || ''), type: i.getAttribute('media-type') || '',
        nav: (i.getAttribute('properties') || '').split(' ').includes('nav')
    }]));
    const names = named(opf, 'itemref').map(r => items.get(r.getAttribute('idref'))?.name).filter(Boolean);
    const sources = await Promise.all(names.map(text));
    const css = await Promise.all([...items.values()].filter(i => i.type === 'text/css').map(i => text(i.name)));
    if (token !== loading) {
        return;
    }
    let total = 0;
    const sections = names.map((name, i) => {
        const body = html(sources[i]).querySelector('body');
        const count = body ? countChars(textOf(body)) : 0;
        const s = { name, body, start: total, count };
        total += count;
        return s;
    }).filter(s => s.body);
    const spine = named(opf, 'spine')[0];
    const mode = named(opf, 'meta').find(m => m.getAttribute('name') === 'primary-writing-mode')?.getAttribute('content') || '';
    book = {
        key: entry.key, sections, total, toc: await readToc(items, spine, sections),
        title: named(opf, 'title')[0]?.textContent.trim() || entry.name,
        vertical: mode ? mode.startsWith('vertical') : /writing-mode\s*:\s*(vertical|tb)-rl/.test(css.join(' ')) ||
            spine?.getAttribute('page-progression-direction') === 'rtl'
    };
    bookStyles(css);
    state.last = entry.key;
    $('books').style.display = 'none';
    $('title').textContent = book.title;
    for (const id of ['toc', 'dir', 'smaller', 'bigger']) {
        $(id).hidden = false;
    }
    bridge.log(`${sections.length} sections, ${total} chars, ${book.vertical ? 'vertical' : 'horizontal'}`);
    const p = place();
    await showSection(Math.min(p.section, sections.length - 1), p.offset);
    showCoverage();
}

async function readToc(items, spine, sections) {
    const nav = [...items.values()].find(i => i.nav);
    const ncx = items.get(spine?.getAttribute('toc')) || [...items.values()].find(i => i.type.includes('ncx'));
    let list = [];
    if (nav) {
        const doc = html(await text(nav.name));
        const root = [...doc.querySelectorAll('nav')].find(n => /toc/.test(n.getAttribute('epub:type') || '')) || doc;
        list = [...root.querySelectorAll('a[href]')].map(a => [textOf(a), nav.name, a.getAttribute('href')]);
    }
    if (list.length === 0 && ncx) {
        list = named(xml(await text(ncx.name)), 'navPoint').map(n => [
            named(n, 'text')[0]?.textContent || '', ncx.name, named(n, 'content')[0]?.getAttribute('src') || '']);
    }
    return list.map(([label, base, href]) => {
        const name = resolve(base, href);
        const index = sections.findIndex(s => s.name === name);
        const id = decodeURIComponent(href.split('#')[1] || '');
        return { label: label.trim(), section: index, offset: index < 0 ? 0 : countBefore(sections[index].body, id) };
    }).filter(t => t.section >= 0 && t.label);
}

async function showCoverage() {
    const token = loading;
    const known = $('known');
    known.hidden = true;
    const lines = book.sections.flatMap(s => textOf(s.body).split('\n').map(l => l.trim()).filter(Boolean));
    const result = await bridge.coverage(lines);
    if (token !== loading || typeof result?.pct !== 'number') {
        return;
    }
    known.style.color = result.pct >= 85 ? '#46d369' : result.pct >= 75 ? '#ef9f27' : '#ff6b6b';
    known.textContent = `● ${Math.round(result.pct)}% known`;
    known.hidden = false;
}

/* --- Showing a section --- */

function clean(body) {
    /* Cleaned while still outside the page, so nothing in it loads */
    const copy = body.cloneNode(true);
    copy.querySelectorAll('script,style,link,iframe,object,embed,form,input,button,video,audio,meta,base,foreignObject').forEach(e => e.remove());
    copy.querySelectorAll('svg').forEach(svg => {
        const image = named(svg, 'image')[0];
        const href = image && (image.getAttribute('href') || image.getAttributeNS('http://www.w3.org/1999/xlink', 'href'));
        if (href) {
            const img = copy.ownerDocument.createElementNS('http://www.w3.org/1999/xhtml', 'img');
            img.setAttribute('src', href);
            svg.replaceWith(img);
        } else {
            svg.remove();
        }
    });
    for (const e of copy.querySelectorAll('*')) {
        for (const a of [...e.attributes]) {
            if (e.localName === 'img' && a.name === 'src') {
                e.setAttribute('data-src', a.value);
            }
            if (!['class', 'lang', 'data-src'].includes(a.name)) {
                e.removeAttribute(a.name);
            }
        }
    }
    return document.importNode(copy, true);
}

async function showSection(index, offset) {
    const token = ++loading;
    const s = book.sections[index];
    const body = clean(s.body);
    const urls = [];
    await Promise.all([...body.querySelectorAll('img')].map(async img => {
        const name = resolve(s.name, img.getAttribute('data-src') || '');
        const data = await bridge.read(name).catch(() => null);
        if (!data) {
            img.remove();
            return;
        }
        const type = /\.png$/i.test(name) ? 'image/png' : /\.webp$/i.test(name) ? 'image/webp' :
            /\.gif$/i.test(name) ? 'image/gif' : /\.svg$/i.test(name) ? 'image/svg+xml' : 'image/jpeg';
        const url = URL.createObjectURL(new Blob([data], { type }));
        urls.push(url);
        img.src = url;
        await img.decode().catch(() => { });
        if (img.naturalWidth <= 160 && img.naturalHeight <= 160) {
            img.classList.add('gaiji');
        }
    }));
    if (token !== loading) {
        urls.forEach(URL.revokeObjectURL);
        return;
    }
    images.forEach(URL.revokeObjectURL);
    images = urls;
    section = index;
    closePopup();
    CSS.highlights.clear();
    closeMenu();
    flow.replaceChildren(...body.childNodes);
    collect();
    flow.classList.toggle('plate', nodes.length === 0 && flow.querySelectorAll('img:not(.gaiji)').length === 1);
    anchor = offset === 'end' ? s.count : offset;
    layout(offset === 'end');
}

/* The section's text nodes (no furigana), alone and grouped by paragraph */
function collect() {
    nodes = [];
    blocks = [];
    let before = 0;
    let owner = null;
    const walker = document.createTreeWalker(flow, NodeFilter.SHOW_TEXT);
    while (walker.nextNode()) {
        const node = walker.currentNode;
        if (node.parentElement.closest('rt,rp')) {
            continue;
        }
        nodes.push({ node, start: before });
        before += countChars(node.data);
        const block = node.parentElement.closest(BLOCKS) || flow;
        if (block !== owner) {
            owner = block;
            blocks.push({ text: '', parts: [], spans: null });
        }
        const b = blocks[blocks.length - 1];
        b.parts.push({ node, start: b.text.length });
        b.text += node.data;
    }
    nodes = nodes.filter(n => n.node.data.trim());
    blocks = blocks.filter(b => b.text.trim());
}

const range = document.createRange();

/* Page a character is on, from where it is drawn */
function pageOf(node, offset) {
    range.setStart(node, offset);
    range.setEnd(node, Math.min(offset + 1, node.length));
    const r = range.getClientRects()[0] || node.parentElement.getBoundingClientRect();
    const f = flow.getBoundingClientRect();
    return Math.floor(((vertical() ? r.top - f.top : r.left - f.left) + 2) / step);
}

/* First index in [0, n) for which test is true (n if none) */
function firstWhere(n, test) {
    let lo = 0, hi = n;
    while (lo < hi) {
        const mid = (lo + hi) >> 1;
        if (test(mid)) {
            hi = mid;
        } else {
            lo = mid + 1;
        }
    }
    return lo;
}

function charsBefore(p) {
    const i = firstWhere(nodes.length, k => pageOf(nodes[k].node, nodes[k].node.length - 1) >= p);
    if (i >= nodes.length) {
        return book.sections[section].count;
    }
    const { node, start } = nodes[i];
    return start + countChars(node.data.slice(0, firstWhere(node.length, k => pageOf(node, k) >= p)));
}

function pageAt(chars) {
    if (chars <= 0 || nodes.length === 0) {
        return 0;
    }
    const i = Math.max(0, firstWhere(nodes.length, k => nodes[k].start > chars) - 1);
    const { node, start } = nodes[i];
    const at = firstWhere(node.length, k => countChars(node.data.slice(0, k + 1)) > chars - start);
    return pageOf(node, Math.min(at, node.length - 1));
}

function layout(toEnd = false) {
    if (!book) {
        return;
    }
    const v = vertical();
    document.body.classList.toggle('vert', v);
    const line = state.size * 2;
    const availW = window.innerWidth - 120;
    const availH = window.innerHeight - TOP - BOTTOM - 48;
    /* Whole lines only, and short enough lines to read comfortably */
    const W = v ? Math.floor(availW / line) * line : Math.min(availW, state.size * 38);
    const H = v ? Math.min(availH, state.size * 42) : Math.floor(availH / line) * line;
    Object.assign(page.style, {
        width: W + 'px', height: H + 'px', left: Math.round((window.innerWidth - W) / 2) + 'px',
        top: Math.round(TOP + (window.innerHeight - TOP - BOTTOM - H) / 2) + 'px'
    });
    Object.assign(flow.style, {
        width: W + 'px', height: H + 'px', columnWidth: (v ? H : W) + 'px', columnGap: GAP + 'px',
        fontSize: state.size + 'px', transform: 'none'
    });
    flow.querySelectorAll('img:not(.gaiji)').forEach(img => {
        const scale = Math.min(W / img.naturalWidth, H / img.naturalHeight, 2);
        img.style.width = Math.floor(img.naturalWidth * scale) + 'px';
        img.style.height = Math.floor(img.naturalHeight * scale) + 'px';
    });
    step = (v ? H : W) + GAP;
    pages = Math.max(1, Math.round(((v ? page.scrollHeight : page.scrollWidth) + GAP) / step));
    goTo(toEnd ? pages - 1 : Math.min(pageAt(anchor), pages - 1), toEnd);
}

function goTo(p, moved = true) {
    if (p !== pageNo) {
        closePopup();
    }
    pageNo = p;
    const shift = -p * step;
    flow.style.transform = vertical() ? `translateY(${shift}px)` : `translateX(${shift}px)`;
    if (moved) {
        anchor = p === 0 ? 0 : charsBefore(p);
    }
    const pos = place();
    pos.section = section;
    pos.offset = anchor;
    pos.pct = Math.round((book.sections[section].start + anchor) / Math.max(1, book.total) * 100);
    bridge.save(state);
    closeMenu();
    update();
    requestHighlight();
}

function turn(direction) {
    if (!book || $('books').style.display === 'block') {
        return;
    }
    $('chapters').style.display = 'none';
    const next = pageNo + direction;
    if (next >= 0 && next < pages) {
        goTo(next);
    } else if (direction > 0 && section + 1 < book.sections.length) {
        showSection(section + 1, 0);
    } else if (direction < 0 && section > 0) {
        showSection(section - 1, 'end');
    } else {
        toast(direction > 0 ? 'End of the book' : 'Start of the book');
    }
}

function update() {
    const at = book.sections[section].start + anchor;
    const pct = at / Math.max(1, book.total) * 100;
    const chapter = chapterNow();
    $('chapter').textContent = chapter ? chapter.label : '';
    $('left').textContent = `${at.toLocaleString()} / ${book.total.toLocaleString()} moji`;
    $('right').textContent = `${Math.round(pct)}%`;
    $('fill').style.width = pct + '%';
    $('dir').textContent = vertical() ? 'Horizontal' : 'Vertical';
}

/* --- Known / unknown words --- */

function visibleBlocks() {
    return blocks.filter(b => {
        const first = b.parts[0].node, last = b.parts[b.parts.length - 1].node;
        return pageOf(first, 0) <= pageNo + 1 && pageOf(last, last.length - 1) >= pageNo;
    });
}

async function requestHighlight(again = false) {
    const token = loading;
    const wanted = visibleBlocks().filter(b => again || !b.spans);
    if (wanted.length > 0) {
        const spans = await bridge.highlight(wanted.map(b => b.text));
        if (!spans || token !== loading) {
            return;
        }
        wanted.forEach((b, i) => { b.spans = spans[i] || []; });
    }
    const marks = { unknown: new Highlight(), learning: new Highlight() };
    for (const b of blocks) {
        for (const [begin, end, status] of b.spans || []) {
            if (!marks[status]) {
                continue;
            }
            /* One range per text node, so furigana between them stays plain */
            for (const { node, start } of b.parts) {
                const from = Math.max(begin, start), to = Math.min(end, start + node.length);
                if (from < to) {
                    marks[status].add(new StaticRange({
                        startContainer: node, startOffset: from - start, endContainer: node, endOffset: to - start
                    }));
                }
            }
        }
    }
    CSS.highlights.set('unknown', marks.unknown);
    CSS.highlights.set('learning', marks.learning);
}

function wordAt(x, y) {
    for (const b of blocks) {
        for (const span of b.spans || []) {
            for (const { node, start } of b.parts) {
                const from = Math.max(span[0], start), to = Math.min(span[1], start + node.length);
                if (from >= to) {
                    continue;
                }
                range.setStart(node, from - start);
                range.setEnd(node, to - start);
                for (const r of range.getClientRects()) {
                    if (x >= r.left && x <= r.right && y >= r.top && y <= r.bottom) {
                        return { status: span[2], key: span[3], word: span[4], line: b.text.trim(), rect: r };
                    }
                }
            }
        }
    }
    return null;
}

const ACTIONS = {
    unknown: [['known', '✓ Known'], ['ignore', '⊘ Ignore']],
    marked: [[null, 'Unmark (known)'], ['ignore', '⊘ Ignore']],
    ignored: [[null, 'Unmark (ignored)'], ['known', '✓ Known']]
};

function popupRect() {
    const frames = [...document.querySelectorAll('iframe.yomitan-popup')];
    for (const host of document.querySelectorAll('*')) {
        if (host.shadowRoot) {
            frames.push(...host.shadowRoot.querySelectorAll('iframe.yomitan-popup'));
        }
    }
    return frames.filter(f => getComputedStyle(f).visibility !== 'hidden')
        .map(f => f.getBoundingClientRect()).find(r => r.width > 0 && r.height > 0) || null;
}

function openMenu(word) {
    const menu = $('menu');
    const title = document.createElement('b');
    title.textContent = word.word;
    menu.replaceChildren(title, ...ACTIONS[word.status].map(([list, label]) => {
        const button = document.createElement('button');
        button.textContent = label;
        button.onclick = async () => {
            closeMenu();
            if (await bridge.mark({ key: word.key, word: word.word, list, line: word.line })) {
                blocks.forEach(b => { b.spans = null; });
                requestHighlight(true);
            } else {
                toast('Could not save that');
            }
        };
        return button;
    }));
    menu.style.display = 'block';
    const pos = placeMenu(popupRect(), word.rect, menu.offsetWidth, menu.offsetHeight, window.innerWidth, window.innerHeight);
    menu.style.left = Math.round(pos.left) + 'px';
    menu.style.top = Math.round(pos.top) + 'px';
}

/* The page under Yomitan's popup is about to change. Asked again shortly
 * after, for a lookup that was still on its way. */
function closePopup() {
    for (const wait of [0, 250]) {
        setTimeout(() => {
            if (popupRect()) {
                bridge.closePopup();
            }
        }, wait);
    }
}

function closeMenu() {
    $('menu').style.display = 'none';
}

/* Before Yomitan's own listeners, so the menu's clicks don't close its popup */
for (const type of ['pointerdown', 'pointerup', 'mousedown', 'mouseup', 'mousemove', 'pointermove', 'click', 'contextmenu']) {
    window.addEventListener(type, e => {
        const inMenu = $('menu').contains(e.target);
        if (type === 'contextmenu') {
            e.preventDefault();
            const word = !inMenu && page.contains(e.target) ? wordAt(e.clientX, e.clientY) : null;
            if (word && ACTIONS[word.status]) {
                openMenu(word);
            } else {
                closeMenu();
            }
        } else if (inMenu) {
            e.stopImmediatePropagation();
            if (type === 'click') {
                e.target.onclick?.();
            }
        } else if (type === 'mousedown' && e.button === 0) {
            closeMenu();
        }
    }, true);
}

/* Done with a word: the popup goes once the mouse has been off the text, the
 * popup and the way between them for a moment (as over subtitles) */
const AWAY_MS = 400;
const AWAY_MARGIN = 30;
let mouse = null;           /* where the cursor is, also over the popup */
let glyph = null;           /* the last character the mouse was on */
let awaySince = 0;

window.addEventListener('mousemove', e => { mouse = { x: e.clientX, y: e.clientY }; }, true);

const near = (rect, margin) => mouse.x >= rect.left - margin && mouse.x <= rect.right + margin &&
    mouse.y >= rect.top - margin && mouse.y <= rect.bottom + margin;

function glyphUnderMouse() {
    const at = document.caretPositionFromPoint(mouse.x, mouse.y);
    const node = at?.offsetNode;
    if (node?.nodeType !== Node.TEXT_NODE || !page.contains(node)) {
        return null;
    }
    for (const i of [at.offset, at.offset - 1]) {
        if (i >= 0 && i < node.length && node.data[i].trim()) {
            range.setStart(node, i);
            range.setEnd(node, i + 1);
            const rect = range.getBoundingClientRect();
            if (near(rect, 2)) {
                return rect;
            }
        }
    }
    return null;
}

setInterval(() => {
    const popup = popupRect();
    const menu = $('menu').style.display === 'block' ? $('menu').getBoundingClientRect() : null;
    const overPopup = mouse && popup && near(popup, 0);
    const on = mouse && !overPopup ? glyphUnderMouse() : null;
    glyph = on || glyph;
    if ((!popup && !menu) || overPopup || on) {
        awaySince = 0;
        return;
    }
    const rects = [popup, menu, glyph].filter(Boolean);
    const zone = {
        left: Math.min(...rects.map(q => q.left)), top: Math.min(...rects.map(q => q.top)),
        right: Math.max(...rects.map(q => q.right)), bottom: Math.max(...rects.map(q => q.bottom))
    };
    if (mouse && near(zone, AWAY_MARGIN)) {
        awaySince = 0;
        return;
    }
    awaySince ||= Date.now();
    if (Date.now() - awaySince >= AWAY_MS) {
        awaySince = 0;
        closeMenu();
        closePopup();
    }
}, 100);

/* --- Bars, buttons, keys --- */

function wake(ms = 2500) {
    document.body.classList.remove('quiet');
    clearTimeout(wake.timer);
    wake.timer = setTimeout(() => {
        if (book && $('books').style.display !== 'block' && $('chapters').style.display !== 'block') {
            document.body.classList.add('quiet');
        }
    }, ms);
}

/* Yomitan only gets the mouse over the book: the title, chapter names and
 * book list are Japanese text too, and would open its popup */
for (const type of ['pointerover', 'pointermove', 'mouseover', 'mousemove']) {
    window.addEventListener(type, e => {
        if (type === 'mousemove' && (e.clientY < TOP || e.clientY > window.innerHeight - BOTTOM)) {
            wake();
        }
        if (e.target.closest?.('.bar, .panel, #toast')) {
            e.stopImmediatePropagation();
        }
    }, true);
}

async function showBooks() {
    loading++;
    closePopup();
    closeMenu();
    $('chapters').style.display = 'none';
    const list = await bridge.books();
    const root = $('books');
    const head = document.createElement('h2');
    head.textContent = 'Light novels';
    const note = document.createElement('p');
    note.className = 'note';
    note.textContent = list.length ? `${list.length} EPUBs in your manga folder` : 'No EPUB files in your manga folder yet';
    root.replaceChildren(head, note);
    let folder = null;
    for (const entry of list) {
        if (entry.folder !== folder) {
            folder = entry.folder;
            const dir = document.createElement('div');
            dir.className = 'dir';
            dir.textContent = folder;
            root.append(dir);
        }
        const row = document.createElement('div');
        row.className = 'row';
        const name = document.createElement('span');
        name.textContent = entry.name;
        const info = document.createElement('small');
        const saved = state.books[entry.key];
        info.textContent = saved ? `${saved.pct ?? 0}%` : '';
        row.append(name, info);
        row.onclick = () => openBook(entry).catch(e => { bridge.log(e.stack || e); toast('Could not open this book: ' + e.message); });
        root.append(row);
    }
    root.style.display = 'block';
    $('title').textContent = 'Light novels';
    $('chapter').textContent = '';
    for (const id of ['toc', 'dir', 'smaller', 'bigger', 'known']) {
        $(id).hidden = true;
    }
    document.body.classList.remove('quiet');
}

function back() {
    if ($('chapters').style.display === 'block') {
        $('chapters').style.display = 'none';
    } else if ($('books').style.display === 'block') {
        bridge.close();
    } else {
        showBooks();
    }
}

function applyTheme() {
    document.documentElement.className = state.theme;
    $('theme').textContent = { dark: 'Dark', sepia: 'Sepia', white: 'White' }[state.theme];
}

function resize(by) {
    state.size = Math.max(16, Math.min(64, state.size + by));
    layout();
}

function flip() {
    place().vertical = !vertical();
    layout();
}

$('back').onclick = back;
$('dir').onclick = flip;
$('smaller').onclick = () => resize(-2);
$('bigger').onclick = () => resize(2);
$('theme').onclick = () => {
    state.theme = THEMES[(THEMES.indexOf(state.theme) + 1) % THEMES.length];
    applyTheme();
    bridge.save(state);
};
$('toc').onclick = () => {
    const panel = $('chapters');
    if (panel.style.display === 'block') {
        panel.style.display = 'none';
        return;
    }
    const current = chapterNow();
    panel.replaceChildren(...book.toc.map(t => {
        const row = document.createElement('div');
        row.className = 'row' + (t === current ? ' on' : '');
        row.textContent = t.label;
        row.onclick = () => { panel.style.display = 'none'; showSection(t.section, t.offset); };
        return row;
    }));
    panel.style.display = 'block';
    panel.querySelector('.on')?.scrollIntoView({ block: 'center' });
};
$('track').onclick = e => {
    const r = $('track').getBoundingClientRect();
    const part = vertical() ? (r.right - e.clientX) / r.width : (e.clientX - r.left) / r.width;
    const at = Math.max(0, Math.min(1, part)) * book.total;
    const i = Math.max(0, firstWhere(book.sections.length, k => book.sections[k].start > at) - 1);
    showSection(i, Math.round(at - book.sections[i].start));
};

/* The empty margins turn the page; the text itself is for Yomitan */
document.body.addEventListener('click', e => {
    if (e.target !== document.body && e.target !== document.documentElement) {
        return;
    }
    const left = e.clientX < window.innerWidth / 2;
    turn(left === vertical() ? 1 : -1);
});
let lastWheel = 0;
window.addEventListener('wheel', e => {
    if (e.target.closest?.('.panel') || Date.now() - lastWheel < 150 || !e.deltaY) {
        return;
    }
    lastWheel = Date.now();
    turn(e.deltaY > 0 ? 1 : -1);
}, { passive: true });

function key(name) {
    switch (name) {
    case 'left': turn(vertical() ? 1 : -1); break;
    case 'right': turn(vertical() ? -1 : 1); break;
    case 'next': turn(1); break;
    case 'prev': turn(-1); break;
    case 'back': back(); break;
    case 'bigger': if (book) { resize(2); } break;
    case 'smaller': if (book) { resize(-2); } break;
    }
}

bridge.onMessage(msg => {
    if (msg.type === 'key') {
        key(msg.key);
    } else if (msg.type === 'cursor') {
        mouse = msg.at;
    } else if (msg.type === 'corners') {
        document.body.classList.toggle('round', msg.round);
    } else if (msg.type === 'show') {
        showBooks();
    }
});

let resizeTimer = 0;
window.addEventListener('resize', () => {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(() => layout(), 80);
});

(async () => {
    const saved = await bridge.state();
    state = { ...state, ...saved, books: saved.books || {} };
    applyTheme();
    await showBooks();
    bridge.log(`page ${window.innerWidth}x${window.innerHeight}`);
})();
