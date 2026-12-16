import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Ripose.Memento

import "../definition"

MpvPlayer {
    id: root

    readonly property bool oscVisible:
        !root.ocrMode && (
            controls.visible ||
            (!Features.isMacos && menu.visible)
        )
    readonly property bool oscHovered:
        !root.ocrMode && (
            subtitleHover.hovered ||
            YomitanOverlay.hover ||
            YomitanOverlay.popupHover ||
            (!Features.isMacos && menu.anyHovered) ||
            controls.menuOpen ||
            controlsHover.hovered
        )

    readonly property bool pause: root.state.pause

    /* Toggl episode logging; Main.qml asks it before quitting */
    property alias toggl: togglLogger

    /* Subtitle matching; the Subtitle menu opens its folder rename */
    property alias subMatcher: subMatcher

    /* Anime library and watch history */
    property alias library: libraryView
    property alias watchTracker: watchTracker
    property alias malView: malView

    /* Manga reader (mokuro) and its Toggl prompt */
    property alias mangaView: mangaView
    property alias mangaListView: mangaListView
    property alias mangaToggl: mangaToggl

    property point cursorPosition: Qt.point(0, 0)

    property bool ocrMode: false

    /* True while the player is paused because the cursor hovered the subtitles
     * (searchPauseOnHover). Cleared as soon as playback resumes for any reason,
     * so a manual pause is never undone by resumeAfterHoverPause(). */
    property bool hoverPaused: false

    /* When the hover pause was started (ms since epoch) */
    property double hoverPauseTime: 0

    signal auxiliarySearchRequested(string text)

    enum OscVisibility
    {
        OscAuto,
        OscVisible,
        OscHidden
    }

    property int oscVisibility: Player.OscAuto

    /* Options window, for screens that cover the menu bar */
    /* Where the last line jump went, so quick repeated presses add up
     * before mpv reports the new position */
    property real lineJumpTarget: -1
    property real lineJumpAt: 0

    /* Fork: line start times of the whole embedded subtitle track, read
     * from the video file by the highlight helper (POST /track, the same
     * read the card builder uses). Memento's list only holds the lines
     * played so far for an embedded track, so without this a line jump
     * after a resume or a seek fell back to mpv's sub-seek. Empty for an
     * external file (already read whole) or when the helper isn't running. */
    property var trackStarts: []
    property string trackKey: ""
    property int trackRequest: 0

    /* Index of the playing embedded track among the file's own subtitle
     * streams (mpv lists those first, in file order), or -1 */
    function embeddedSubStream() {
        const tracks = root.state.subtitleTracks;
        const sid = root.state.sid;
        let index = 0;
        for (let i = 0; i < tracks.length; ++i) {
            if (tracks[i].id === sid) {
                return tracks[i].external ? -1 : index;
            }
            if (!tracks[i].external) {
                ++index;
            }
        }
        return -1;
    }

    function loadTrackStarts() {
        const path = root.state.path || "";
        const stream = root.embeddedSubStream();
        const key = stream >= 0 && path.length > 0 ? path + "#" + stream : "";
        if (key === root.trackKey) {
            return;
        }
        root.trackKey = key;
        root.trackStarts = [];
        const request = ++root.trackRequest;
        if (key.length === 0) {
            return;
        }
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE ||
                request !== root.trackRequest || xhr.status !== 200) {
                return;
            }
            let lines = [];
            try {
                lines = JSON.parse(xhr.responseText).lines || [];
            } catch (e) {
                return;
            }
            const starts = [];
            for (const line of lines) {
                if (String(line.text ?? "").trim().length > 0 &&
                    typeof line.start === "number") {
                    starts.push(line.start);
                }
            }
            root.trackStarts = starts;
        };
        xhr.open("POST", "http://127.0.0.1:8766/track");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({ file: path, stream: stream }));
    }

    /* Read the track once the file's tracks are known; track list changes
     * re-check, but the same file and stream isn't read twice */
    Timer {
        id: trackStartsTimer
        interval: 1500
        onTriggered: root.loadTrackStarts()
    }
    Connections {
        target: root.state
        function onPathChanged() { trackStartsTimer.restart(); }
        function onSidChanged() { trackStartsTimer.restart(); }
        function onSubtitleTracksChanged() { trackStartsTimer.restart(); }
    }

    /**
     * Jump to the previous (-1) or next (1) dialogue line. Uses the subtitle
     * list's times, plus the whole embedded track's (trackStarts) so lines
     * that haven't been played yet work in an .mkv too; mpv's sub-seek only
     * when neither knows a line. Times are shifted by the subtitle delay,
     * as in the card builder.
     */
    function jumpLine(direction) {
        const model = SubtitleLists.primary;
        let pos = root.state.timePosition;
        if (root.lineJumpTarget >= 0 && Date.now() - root.lineJumpAt < 1500) {
            pos = root.lineJumpTarget;
        }
        const eps = 0.05;
        const delay = root.state.subtitle ? root.state.subtitle.delay : 0;
        const starts = [];
        if (model) {
            for (let r = 0; r < model.rowCount(); ++r) {
                const index = model.index(r, 0);
                const text = model.data(index, SubtitleListModel.TextRole) ?? "";
                if (text.trim().length > 0) {
                    starts.push(model.data(index, SubtitleListModel.StartRole) + delay);
                }
            }
        }
        for (const s of root.trackStarts) {
            starts.push(s + delay);
        }
        let target = -1;
        if (direction > 0) {
            for (const s of starts) {
                if (s > pos + eps && (target < 0 || s < target)) {
                    target = s;
                }
            }
        } else {
            /* Start of the current line, then the line before it */
            let current = -1;
            for (const s of starts) {
                if (s <= pos + eps && s > current) {
                    current = s;
                }
            }
            for (const s of starts) {
                if (s < current - eps && s > target) {
                    target = s;
                }
            }
        }
        if (target >= 0) {
            root.lineJumpTarget = target;
            root.lineJumpAt = Date.now();
            root.controller.seek(target);
        } else {
            root.lineJumpTarget = -1;
            root.controller.subtitleSeek(direction, true);
        }
    }

    function openOptions() {
        menu.openOptions();
    }

    /**
     * Shows the OSC with fade in.
     */
    function showOsc() {
        if (root.ocrMode)
        {
            return;
        }

        if (root.oscVisibility === Player.OscHidden)
        {
            return;
        }

        if (!Features.isMacos)
        {
            menuFadeOut.stop();
            menuFadeIn.start();
        }
        controlsFadeOut.stop();
        controlsFadeIn.start();
    }

    /**
     * Hides the OSC with fade out.
     *
     * @param force Unconditionally hide the OSC if true.
     */
    function hideOsc(force) {
        if (!force && root.oscVisibility === Player.OscVisible)
        {
            return;
        }

        if (!Features.isMacos)
        {
            menuFadeIn.stop();
            menuFadeOut.start();
        }
        controlsFadeIn.stop();
        controlsFadeOut.start();
    }

    /**
     * Put the player into OCR mode.
     */
    function startOcrMode() {
        ocrOverlay.start();
    }

    /**
     * Get the player out of OCR mode.
     */
    function cancelOcrMode() {
        ocrOverlay.cancel();
    }

    /**
     * Handles mouse movement.
     */
    function mouseMoved(x, y) {
        root.controller.sendMouse(x, y);
        cursorTimer.restart();
    }

    /**
     * Resumes playback if it was paused by hovering the subtitles, the cursor
     * is no longer on them and no dictionary popup is open.
     */
    function resumeAfterHoverPause() {
        if (!root.hoverPaused)
        {
            return;
        }
        if (!MementoSettings.searchResumeOnHoverExit)
        {
            root.hoverPaused = false;
            return;
        }
        if (subtitleHover.hovered || definitionPopup.visible ||
                YomitanOverlay.hover || YomitanOverlay.popupHover ||
                YomitanOverlay.popupOpen || Utils.modalDialogs > 0 ||
                root.fillsRunning > 0)
        {
            return;
        }
        root.hoverPaused = false;
        if (root.state.pause)
        {
            root.controller.play();
        }
    }

    /* After a lookup the popup stays open on its own. When the video was
     * paused by hovering, close it once the cursor is on neither the
     * subtitles nor the popup, so playback can resume. The wait lets the
     * cursor cross the gap between the subtitles and the popup. */
    Timer {
        id: popupLeaveTimer
        interval: 400
        onTriggered: {
            if (root.hoverPaused &&
                    MementoSettings.searchResumeOnHoverExit &&
                    definitionPopup.visible &&
                    !subtitleHover.hovered &&
                    !popupHover.hovered &&
                    Utils.modalDialogs === 0)
            {
                definitionPopup.clearResults();
            }
        }
    }

    /* Fork (Yomitan overlay): the subtitles count as hovered while the
     * cursor is on the overlay's copy of them */
    readonly property bool textHovered: subtitleHover.hovered || YomitanOverlay.hover

    onTextHoveredChanged: {
        if (!root.textHovered)
        {
            hoverResumeTimer.restart();
            popupLeaveTimer.restart();
            overlayLeaveTimer.restart();
        }
        else if (MementoSettings.searchPauseOnHover)
        {
            hoverResumeTimer.stop();
            popupLeaveTimer.stop();
            overlayLeaveTimer.stop();
            /* Only a pause started here may be resumed automatically */
            if (!root.state.pause)
            {
                root.hoverPaused = true;
                root.hoverPauseTime = Date.now();
            }
            root.controller.pause();
        }
    }

    /* Like popupLeaveTimer, for Yomitan's popup: close it once the cursor
     * is on neither the subtitles nor the popup, so playback can resume */
    Timer {
        id: overlayLeaveTimer
        interval: 400
        onTriggered: {
            /* Any pause (hover or manual): leaving the word closes it */
            if (YomitanOverlay.popupOpen &&
                    !root.textHovered &&
                    !YomitanOverlay.popupHover &&
                    Utils.modalDialogs === 0)
            {
                YomitanOverlay.closePopup();
            }
        }
    }

    Connections {
        target: YomitanOverlay
        function onHoverChanged() {
            if (YomitanOverlay.hover || YomitanOverlay.popupHover)
            {
                overlayLeaveTimer.stop();
            }
            else
            {
                overlayLeaveTimer.restart();
            }
        }
        function onPopupHoverChanged() {
            onHoverChanged();
        }
        function onPopupOpenChanged() {
            if (!YomitanOverlay.popupOpen)
            {
                interactiveTimer.restart();
                hoverResumeTimer.restart();
            }
        }
        function onNoteAdded(info) {
            if (info.held) {
                root.holdCard(info);
            } else {
                root.fillYomitanNote(info);
            }
        }
    }

    /**
     * Fork: Yomitan added a card. Memento adds what it knows (sentence
     * audio, screenshot or manga page, title...) to its empty fields, after
     * the card builder when that is on (video only).
     * @param info {time, fields} from the overlay; time 0 = newest card.
     */
    function fillYomitanNote(info) {
        const reading = mangaView.visible && mangaView.reader.visible;
        const time = info.time ?? 0;
        if (!reading && MementoSettings.searchCardBuilder)
        {
            overlayCardBuilder.noteTime = time;
            overlayCardBuilder.useTrack(root.state);
            if (overlayCardBuilder.openForHeadword(root.headwordOf(info.fields ?? {})))
            {
                return;
            }
        }
        root.fillNoteNow(time);
    }

    /* The word of a card Yomitan added: a field named like a word field
     * first (not Expression: on Japanese miners that's the sentence), else
     * the first short field that isn't audio or a picture */
    function headwordOf(fields) {
        const clean = v => String(v ?? "").replace(/\[sound:[^\]]*\]/g, "")
                                          .replace(/<[^>]*>/g, "").trim();
        const preferred = ["word", "vocab", "vocabulary", "term", "target", "front", "key"];
        for (const want of preferred)
        {
            for (const name in fields)
            {
                const value = clean(fields[name]);
                if (name.toLowerCase() === want && value.length > 0)
                {
                    return value;
                }
            }
        }
        for (const name in fields)
        {
            const value = clean(fields[name]);
            if (value.length > 0 && value.length <= 20)
            {
                return value;
            }
        }
        return "";
    }

    /* sentence = the card builder's text (lines added, edits, or the
     * whole line where Yomitan cut it at 。): Reading is fixed to match */
    /* done (optional) runs once the fill is over: the picture is the
     * frame showing when the fill gets to it, so the review must not move
     * the player to the next card before then (fork.10 gave every card
     * the next card's picture, the last one the end of the episode).
     * A hover pause isn't resumed while a fill runs, for the same reason. */
    property int fillsRunning: 0
    function fillNoteNow(time, sentence, done) {
        ++root.fillsRunning;
        AnkiClient.fillNewNote(time).then(function(result) {
            root.fillsRunning = Math.max(0, root.fillsRunning - 1);
            if (done)
            {
                done();
            }
            else if (!root.reviewOpen)
            {
                /* the resume after a hover pause waited for the picture */
                hoverResumeTimer.restart();
            }
            if (result.success && sentence)
            {
                root.fixReading(result.id, sentence);
            }
            if (!result.success)
            {
                root.controller.showText(qsTr("Card not filled: %1").arg(result.error));
            }
            else if (result.filled.length > 0)
            {
                root.controller.showText(qsTr("Card filled: %1").arg(result.filled.join(", ")));
            }
            else
            {
                root.controller.showText(qsTr("Card added (no empty fields to fill)"));
            }
        });
    }

    /* The card template shows the sentence from Reading (AJT furigana of
     * the sentence), which AJT made when the card was added, from the
     * hovered row only when Yomitan added it straight away. When the
     * note has a Reading field whose text isn't the builder's sentence,
     * the highlight helper (port 8766, furigana.py: AJT's own generator)
     * makes the sentence's furigana and it's written there. No helper =
     * Reading left as is. In the review AJT already had the whole
     * sentence, so this finds nothing to do. */
    function fixReading(id, sentence) {
        if (!id) {
            return;
        }
        const flat = t => String(t ?? "").replace(/<[^>]*>/g, "").replace(/&nbsp;/g, " ")
                                         .replace(/&lt;/g, "<").replace(/&gt;/g, ">")
                                         .replace(/&quot;/g, "\"").replace(/&amp;/g, "&")
                                         .replace(/\[[^\]]*\]/g, "").replace(/\s+/g, "");
        overlayCardBuilder.ankiCall("notesInfo", { notes: [id] }, function(infos, error) {
            const fields = !error && infos && infos[0] ? infos[0].fields : null;
            if (!fields || !fields.Reading || flat(fields.Reading.value) === flat(sentence)) {
                return;
            }
            /* only when the sentence field really holds the builder's
             * text, so Reading never shows a sentence the card hasn't */
            const holder = Object.keys(fields).find(name =>
                name !== "Reading" && flat(fields[name].value) === flat(sentence));
            if (!holder) {
                return;
            }
            const xhr = new XMLHttpRequest();
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== XMLHttpRequest.DONE) {
                    return;
                }
                let reading = "";
                try {
                    reading = JSON.parse(xhr.responseText).reading ?? "";
                } catch (e) {
                    reading = "";
                }
                if (flat(reading) !== flat(sentence)) {
                    console.warn("Reading not updated: no furigana from the helper");
                    return;
                }
                overlayCardBuilder.ankiCall("updateNoteFields",
                    { note: { id: id, fields: { Reading: reading } } },
                    function(r, err) {
                        if (err) {
                            console.warn("Reading not updated:", err);
                        }
                    });
            };
            xhr.open("POST", "http://127.0.0.1:8766/furigana");
            xhr.setRequestHeader("Content-Type", "application/json");
            xhr.send(JSON.stringify({ text: sentence }));
        });
    }

    CardBuilderDialog {
        id: overlayCardBuilder
        property double noteTime: 0
        onAccepted: {
            if (root.reviewOpen) {
                root.reviewSave(false, true);
                return;
            }
            root.fillNoteNow(overlayCardBuilder.noteTime, overlayCardBuilder.acceptedText);
            AnkiClient.clearCardBuilderOverride();
        }
        /* Review: the card list's buttons */
        onReviewBare: {
            overlayCardBuilder.close();
            root.reviewSave(true, false);
        }
        onReviewDelete: root.reviewDelete()
        onReviewSelect: function(id) {
            overlayCardBuilder.close();
            root.reviewGo(id);
        }
        onReviewClose: root.reviewFinish()
        /* Resume (if the hover paused it) only once the builder is closed */
        onClosed: {
            if (!root.reviewOpen) {
                hoverResumeTimer.restart();
            }
        }
    }

    /* ---- Fork: review cards later --------------------------------------
     * Cards Yomitan adds from subtitles are held by the overlay (not in
     * Anki yet). Each one keeps its note, file and position; it's added
     * to Anki when reviewed (card builder, Enter), or all at once with
     * their defaults. The list is saved, so cards wait across restarts. */

    property var reviewQueue: root.readReviewQueue()
    /* Cards of the file that's open */
    readonly property int reviewHere: {
        const path = root.state.path ?? "";
        return path.length > 0 ? root.reviewQueue.filter(c => c.file === path).length : 0;
    }
    readonly property int reviewCount: root.reviewQueue.length
    /* The cards of this review (ids, in order) */
    property var reviewIds: []
    property bool reviewOpen: false
    /* Adding the cards with their defaults, one after another */
    property bool reviewAuto: false
    property string reviewCurrent: ""
    /* Where the review started: {path, pos, paused, library} */
    property var reviewOrigin: null
    property string reviewAskedPath: ""
    property bool reviewAskWaiting: false
    property string reviewAskPath: ""
    property bool reviewAskPaused: false
    /* Cards of this review whose line couldn't be found (kept, skipped) */
    property var reviewSkipped: []
    /* The review is opening a file: it must stay paused (Main.qml plays
     * every file that loads otherwise) */
    property bool reviewLoading: false

    function optionOn(key, fallback) {
        const value = WatchHistory.option(key, fallback);
        return value === true || value === "true" || value === 1 || value === "1";
    }

    function readReviewQueue() {
        try {
            const list = JSON.parse(String(WatchHistory.option("review-queue", "[]")));
            return Array.isArray(list) ? list.filter(c => c && c.note && c.file) : [];
        } catch (e) {
            return [];
        }
    }

    function saveReviewQueue(list) {
        root.reviewQueue = list;
        WatchHistory.setOption("review-queue", JSON.stringify(list));
    }

    function reviewCard(id) {
        return root.reviewQueue.find(c => c.id === id) ?? null;
    }

    /* The cards of this review that are still waiting */
    function reviewCards() {
        return root.reviewIds.map(id => root.reviewCard(id)).filter(c => c !== null);
    }

    /* The overlay held a card Yomitan added */
    function holdCard(info) {
        const note = info.note;
        const path = root.state.path ?? "";
        if (!note) {
            return;
        }
        if (!root.optionOn("review-later", true) || path.length === 0) {
            root.addHeldNow(info);
            return;
        }
        const card = {
            id: String(Date.now()) + "-" + Math.floor(Math.random() * 1000000),
            note: note,
            word: root.headwordOf(note.fields ?? {}),
            file: path,
            pos: root.state.timePosition ?? 0,
            episode: root.toggl.label(),
            added: Date.now()
        };
        root.saveReviewQueue(root.reviewQueue.concat([card]));
        cardNote.show(card);
    }

    /* Review later is off: add the held card now, then fill it as before */
    function addHeldNow(info) {
        const added = Date.now();
        overlayCardBuilder.ankiCall("addNote", { note: info.note }, function(id, error) {
            if (error || !id) {
                root.controller.showText(qsTr("Card not added: %1").arg(error || qsTr("no reply")));
                return;
            }
            root.fillYomitanNote({ time: added, fields: info.note.fields ?? {} });
        });
    }

    /* From the video: this episode's cards (one of them first). From the
     * Library (no video): every card, opening each episode as needed. */
    /* forPath: review that episode's cards (the end-of-episode question,
     * asked even when autoplay has already opened the next episode) */
    function openReview(firstId, forPath) {
        if (root.reviewOpen || root.reviewQueue.length === 0) {
            return;
        }
        const path = root.state.path ?? "";
        const fromVideo = path.length > 0 && !libraryView.visible;
        const target = forPath ? forPath : (fromVideo ? path : "");
        const cards = target.length > 0 ? root.reviewQueue.filter(c => c.file === target)
                                        : root.reviewQueue.slice();
        if (cards.length === 0) {
            if (!forPath) {
                root.controller.showText(qsTr("These cards are from other episodes: review them from the Library"));
            }
            return;
        }
        /* Same episode first, then in the order they were added */
        root.reviewIds = cards.map(c => c.id);
        root.reviewSkipped = [];
        root.reviewOrigin = {
            path: fromVideo ? path : "",
            pos: root.state.timePosition ?? 0,
            /* The end-of-episode question paused the video: go back to how
             * it was before that */
            paused: root.reviewAskPaused ? false : root.state.pause,
            library: libraryView.visible
        };
        root.reviewAskPaused = false;
        /* The review opens another file: the one playing is saved first,
         * then nothing is saved or counted until the review ends */
        if (cards.some(c => c.file !== path)) {
            if (fromVideo) {
                root.watchTracker.flush();
            }
            root.watchTracker.suspended = true;
            root.toggl.suspended = true;
        }
        if (!fromVideo) {
            libraryView.visible = false;
        }
        root.hoverPaused = false;
        root.controller.pause();
        root.reviewOpen = true;
        const first = firstId && root.reviewIds.indexOf(firstId) >= 0 ? firstId : root.reviewIds[0];
        root.reviewGo(first);
    }

    /* Add every card of this episode with its defaults (no builder) */
    function addAllAsIs(forPath) {
        root.openReview("", forPath);
        if (root.reviewOpen) {
            root.reviewAuto = true;
        }
    }

    /* Show a card: open its episode if needed, go to its moment, then
     * open the builder (or add it at once when adding all) */
    function reviewGo(id) {
        const card = root.reviewCard(id);
        if (!card) {
            root.reviewNext();
            return;
        }
        root.reviewCurrent = id;
        overlayCardBuilder.queueCards = root.reviewCards();
        overlayCardBuilder.queueIndex = overlayCardBuilder.queueCards.findIndex(c => c.id === id);
        if ((root.state.path ?? "") !== card.file) {
            root.reviewLoading = true;
            root.controller.loadFile(card.file, false, [`start=${Math.max(0, card.pos)}`, "pause=yes"]);
        } else {
            root.controller.pause();
            root.controller.seek(card.pos);
        }
        reviewWait.begin(card.file, card.pos, function(ok) {
            if (!ok) {
                root.controller.showText(qsTr("Couldn't open %1 for this card").arg(card.episode || card.file));
                root.reviewFinish();
                return;
            }
            if (root.reviewAuto) {
                root.reviewSave(false, false);
                return;
            }
            root.reviewOpenBuilder(card, 0);
        });
    }

    /* Opens the builder at the card's line. A file that has just been
     * opened shows its subtitle a moment after the frame, so it's tried
     * again for up to 6 s (seeking to the card again now and then). A card
     * whose line never shows is never added on its own: it stays in the
     * list and the review moves on. */
    function reviewOpenBuilder(card, tries) {
        if (!root.reviewOpen || root.reviewCurrent !== card.id) {
            return;
        }
        /* The builder takes the line showing now: the card's moment */
        if (!root.state.pause || Math.abs((root.state.timePosition ?? -100) - card.pos) > 0.5) {
            root.controller.pause();
            root.controller.seek(card.pos);
        } else {
            overlayCardBuilder.useTrack(root.state);
            if (overlayCardBuilder.openForHeadword(card.word)) {
                return;
            }
        }
        if (tries < 30) {
            if (tries % 10 === 9) {
                root.controller.seek(card.pos);
            }
            reviewRetry.card = card;
            reviewRetry.tries = tries + 1;
            reviewRetry.restart();
            return;
        }
        root.reviewSkipped = root.reviewSkipped.concat([card.id]);
        root.controller.showText(qsTr("Couldn't find the line for %1: it stays in the list").arg(card.word));
        root.reviewNext();
    }

    Timer {
        id: reviewRetry
        interval: 200
        property var card: null
        property int tries: 0
        onTriggered: {
            if (reviewRetry.card) {
                root.reviewOpenBuilder(reviewRetry.card, reviewRetry.tries);
            }
        }
    }

    /* Add the current card to Anki, then fill it (sentence, audio,
     * picture) unless bare; override = the builder's choices are set */
    function reviewSave(bare, override) {
        const card = root.reviewCard(root.reviewCurrent);
        if (!card) {
            root.reviewNext();
            return;
        }
        const added = Date.now();
        const sentence = override && !bare ? overlayCardBuilder.acceptedText : "";
        if (root.reviewAuto) {
            const total = root.reviewIds.length;
            const left = root.reviewCards().length;
            root.controller.showText(qsTr("Adding cards %1 / %2").arg(total - left + 1).arg(total));
        }
        /* The builder's text goes into the sentence field BEFORE the card
         * reaches Anki: AJT then makes Reading from the whole sentence
         * when the card is added, and the fill finds it already there */
        let note = card.note;
        if (override && !bare) {
            note = Object.assign({}, card.note, {
                fields: root.sentenceFields(card.note.fields ?? {},
                                            overlayCardBuilder.acceptedText)
            });
        }
        overlayCardBuilder.ankiCall("addNote", { note: note }, function(id, error) {
            if (error || !id) {
                if (override) {
                    AnkiClient.clearCardBuilderOverride();
                }
                root.controller.showText(qsTr("%1 not added: %2").arg(card.word).arg(error || qsTr("no reply")));
                /* Kept in the list; stop adding the rest automatically */
                root.reviewAuto = false;
                root.reviewGo(card.id);
                return;
            }
            root.saveReviewQueue(root.reviewQueue.filter(c => c.id !== card.id));
            if (bare) {
                if (override) {
                    AnkiClient.clearCardBuilderOverride();
                }
                root.reviewNext();
                return;
            }
            /* fillNewNote reads the builder's choices before its first
             * wait, so the override can be cleared at once; the next card
             * only once the fill has taken this card's picture */
            root.fillNoteNow(added, sentence, function() {
                if (root.reviewOpen) {
                    root.reviewNext();
                }
            });
            if (override) {
                AnkiClient.clearCardBuilderOverride();
            }
        });
    }

    /* Yomitan only takes the hovered row (or up to 。), and none of the
     * lines added in the builder. The profile's {sentence} field(s) get the
     * builder's text, the word Yomitan marked kept marked; same rule as
     * AnkiClient::fillNewNote. A note without such a field is left to the
     * fill. */
    function sentenceFields(fields, text) {
        if (String(text ?? "").trim().length === 0) {
            return fields;
        }
        const esc = t => t.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                          .replace(/>/g, "&gt;").replace(/"/g, "&quot;");
        const copy = Object.assign({}, fields);
        for (const name of AnkiClient.sentenceFieldNames()) {
            if (!(name in fields)) {
                continue;
            }
            let value = esc(String(text));
            const mark = /<(b|strong|u|span)[^>]*>([^<]+)<\/\1>/i.exec(String(fields[name]));
            if (mark) {
                const word = esc(mark[2]);
                const at = value.indexOf(word);
                if (at >= 0) {
                    value = value.slice(0, at) + mark[0] + value.slice(at + word.length);
                }
            }
            copy[name] = value.replace(/\n/g, "<br>");
        }
        return copy;
    }

    /* Drop the current card (never reaches Anki) */
    function reviewDelete() {
        const card = root.reviewCard(root.reviewCurrent);
        overlayCardBuilder.close();
        if (card) {
            overlayCardBuilder.forgetMined(card.word);
            root.saveReviewQueue(root.reviewQueue.filter(c => c.id !== card.id));
        }
        root.reviewNext();
    }

    /* The next waiting card of this review, or the end */
    function reviewNext() {
        const cards = root.reviewCards().filter(c => root.reviewSkipped.indexOf(c.id) < 0);
        if (cards.length === 0) {
            root.reviewFinish();
            return;
        }
        root.reviewGo(cards[0].id);
    }

    /* Back to where the review started */
    function reviewFinish() {
        reviewWait.stop();
        reviewRetry.stop();
        root.reviewLoading = false;
        root.reviewSkipped = [];
        overlayCardBuilder.queueCards = null;
        if (overlayCardBuilder.opened) {
            overlayCardBuilder.close();
        }
        const origin = root.reviewOrigin;
        root.reviewOpen = false;
        root.reviewAuto = false;
        root.reviewCurrent = "";
        root.reviewIds = [];
        root.reviewOrigin = null;
        if (!origin) {
            return;
        }
        const resumeTracking = function() {
            root.watchTracker.suspended = false;
            root.toggl.suspended = false;
        };
        if (origin.path.length > 0) {
            if ((root.state.path ?? "") === origin.path) {
                /* Same episode: back to the moment it was at */
                root.controller.seek(origin.pos);
                if (!origin.paused) {
                    root.controller.play();
                }
                resumeTracking();
                return;
            }
            /* The review opened another episode: back to the one that was
             * playing; counted again once it's there */
            root.reviewLoading = true;
            root.controller.loadFile(origin.path, false, [`start=${Math.max(0, origin.pos)}`, "pause=yes"]);
            reviewWait.begin(origin.path, origin.pos, function() {
                resumeTracking();
                if (!origin.paused) {
                    root.controller.play();
                }
            });
            return;
        }
        /* From the Library: close the episode it opened, unsaved */
        if ((root.state.path ?? "").length > 0) {
            root.controller.stop();
        }
        Qt.callLater(function() {
            root.watchTracker.suspended = false;
            root.toggl.suspended = false;
            if (origin.library) {
                libraryView.open();
            }
        });
    }

    /* Asked after an episode with cards waiting */
    function askReview(path) {
        const cards = root.reviewQueue.filter(c => c.file === path);
        if (cards.length === 0 || root.reviewOpen || libraryView.visible) {
            return;
        }
        root.reviewAskedPath = path;
        root.reviewAskPath = path;
        /* Autoplay may already be playing the next episode: paused while
         * asking, played again on Later */
        root.reviewAskPaused = !root.state.pause && (root.state.path ?? "").length > 0;
        if (root.reviewAskPaused) {
            root.controller.pause();
        }
        reviewAsk.open();
    }

    /* Waits until the card's file is open at the card's moment */
    Timer {
        id: reviewWait
        interval: 100
        repeat: true
        property string file: ""
        property real pos: 0
        property int ticks: 0
        property int settled: 0
        property var done: null

        function begin(file, pos, done) {
            reviewWait.file = file;
            reviewWait.pos = pos;
            reviewWait.done = done;
            reviewWait.ticks = 0;
            reviewWait.settled = 0;
            reviewWait.restart();
        }

        onTriggered: {
            reviewWait.ticks += 1;
            const here = (root.state.path ?? "") === reviewWait.file && root.state.duration > 0 &&
                         Math.abs((root.state.timePosition ?? -100) - reviewWait.pos) < 0.5;
            /* A few ticks more so the frame and the subtitle line are there */
            reviewWait.settled = here ? reviewWait.settled + 1 : 0;
            if (reviewWait.settled >= 3 || reviewWait.ticks > 150) {
                reviewWait.stop();
                root.reviewLoading = false;
                const done = reviewWait.done;
                reviewWait.done = null;
                if (done) {
                    done(reviewWait.settled >= 3);
                }
                return;
            }
            /* Loaded but not where the card is (resume seek, etc.) */
            if ((root.state.path ?? "") === reviewWait.file && root.state.duration > 0 &&
                reviewWait.settled === 0 && reviewWait.ticks % 10 === 0) {
                root.controller.pause();
                root.controller.seek(reviewWait.pos);
            }
        }
    }

    Connections {
        target: watchTracker
        function onFinished(path) {
            if (root.reviewOpen || path === root.reviewAskedPath ||
                !root.optionOn("review-ask", true) ||
                !root.reviewQueue.some(c => c.file === path)) {
                return;
            }
            root.reviewAskPath = path;
            reviewAskTimer.restart();
        }
    }

    /* The Toggl prompt opens a moment after the end: wait for it, and ask
     * once it's answered */
    Timer {
        id: reviewAskTimer
        interval: 1500
        onTriggered: {
            if (togglLogger.promptOpen) {
                root.reviewAskWaiting = true;
            } else {
                root.askReview(root.reviewAskPath);
            }
        }
    }

    Connections {
        target: togglLogger
        function onPromptClosed() {
            if (root.reviewAskWaiting) {
                root.reviewAskWaiting = false;
                root.askReview(root.reviewAskPath);
            }
        }
    }

    /* "Card added" note in the corner while watching */
    Rectangle {
        id: cardNote
        z: 50
        property var card: null
        anchors {
            top: parent.top
            right: parent.right
            topMargin: 56
            rightMargin: 24
        }
        width: cardNoteRow.implicitWidth + 28
        height: 44
        radius: 12
        color: "#e61b1b1f"
        border.color: Qt.rgba(1, 1, 1, 0.1)
        opacity: 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }

        function show(card) {
            cardNote.card = card;
            cardNote.opacity = 1;
            cardNoteTimer.restart();
        }

        Timer {
            id: cardNoteTimer
            interval: 3000
            onTriggered: {
                if (cardNoteHover.hovered) {
                    cardNoteTimer.restart();
                } else {
                    cardNote.opacity = 0;
                }
            }
        }
        HoverHandler {
            id: cardNoteHover
        }
        Row {
            id: cardNoteRow
            anchors.centerIn: parent
            spacing: 10
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "✓"
                color: "#46d369"
                font.pixelSize: 16
                font.bold: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: cardNote.card ? cardNote.card.word : ""
                color: "white"
                font.pixelSize: 15
                font.bold: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.reviewHere === 1 ? qsTr("Card added · review after the episode") :
                      qsTr("Card added · %1 to review after the episode").arg(root.reviewHere)
                color: "#b8b8bd"
                font.pixelSize: 13
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Edit now")
                color: editNowArea.containsMouse ? "white" : "#ff6b6e"
                font.pixelSize: 13
                font.bold: true
                font.underline: editNowArea.containsMouse
                MouseArea {
                    id: editNowArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const card = cardNote.card;
                        cardNote.opacity = 0;
                        if (card) {
                            root.openReview(card.id);
                        }
                    }
                }
            }
        }
    }

    /* After an episode: review its cards now or later */
    Dialog {
        id: reviewAsk
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(460, parent ? parent.width - 40 : 460)
        modal: true
        closePolicy: Popup.NoAutoClose
        padding: 22
        topPadding: 20
        header: null
        footer: null
        leftInset: 0
        topInset: 0
        rightInset: 0
        bottomInset: 0
        background: Rectangle {
            color: "#1b1b1f"
            radius: 14
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
        }
        Overlay.modal: Rectangle {
            color: "#99000000"
        }
        onVisibleChanged: Utils.modalDialogs = Math.max(0, Utils.modalDialogs + (visible ? 1 : -1))

        readonly property var cards: root.reviewQueue.filter(c => c.file === root.reviewAskPath)

        function later() {
            reviewAsk.close();
            reviewAsk.resume();
        }
        /* Plays again what asking paused */
        function resume() {
            if (root.reviewAskPaused) {
                root.reviewAskPaused = false;
                root.controller.play();
            }
        }
        function now() {
            reviewAsk.close();
            root.openReview("", root.reviewAskPath);
            if (!root.reviewOpen) {
                reviewAsk.resume();
            }
        }
        function all() {
            reviewAsk.close();
            root.addAllAsIs(root.reviewAskPath);
            if (!root.reviewOpen) {
                reviewAsk.resume();
            }
        }

        Shortcut {
            sequences: ["Return", "Enter"]
            enabled: reviewAsk.opened
            onActivated: reviewAsk.now()
        }
        Shortcut {
            sequence: "Escape"
            enabled: reviewAsk.opened
            onActivated: reviewAsk.later()
        }

        contentItem: ColumnLayout {
            spacing: 12

            Label {
                text: reviewAsk.cards.length === 1 ? qsTr("1 card to review") :
                      qsTr("%1 cards to review").arg(reviewAsk.cards.length)
                color: "white"
                font.pixelSize: 20
                font.bold: true
            }
            Label {
                Layout.fillWidth: true
                text: qsTr("From %1. They're added to Anki once you've checked them.")
                          .arg(reviewAsk.cards.length > 0 ? (reviewAsk.cards[0].episode || qsTr("this episode")) : "")
                color: "#9a9a9f"
                wrapMode: Text.Wrap
            }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: reviewAsk.cards
                    delegate: Rectangle {
                        required property var modelData
                        width: askWord.implicitWidth + 20
                        height: 28
                        radius: 14
                        color: "#26262b"
                        Label {
                            id: askWord
                            anchors.centerIn: parent
                            text: modelData.word
                            color: "#e6e6e6"
                            font.pixelSize: 14
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 10
                AskButton {
                    Layout.fillWidth: true
                    text: qsTr("Review now")
                    pad: "A"
                    main: true
                    onClicked: reviewAsk.now()
                }
                AskButton {
                    Layout.fillWidth: true
                    text: qsTr("Later")
                    pad: "B"
                    onClicked: reviewAsk.later()
                }
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("Add all as they are")
                color: addAllHover.hovered ? "#dddddd" : "#9a9a9f"
                font.pixelSize: 12
                font.underline: true
                HoverHandler { id: addAllHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: reviewAsk.all() }
            }
        }
    }

    /* Button of the review question: white main, outlined other, with the
     * controller letter */
    component AskButton: Rectangle {
        id: askButton
        property string text: ""
        property string pad: ""
        property bool main: false
        signal clicked()
        implicitHeight: 42
        radius: 10
        color: askButton.main ? (askArea.containsMouse ? "#ffffff" : "#e6e6e6") :
                                (askArea.containsMouse ? "#2a2a30" : "transparent")
        border.width: askButton.main ? 0 : 1
        border.color: "#4a4a50"
        Row {
            anchors.centerIn: parent
            spacing: 8
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                radius: 10
                color: askButton.main ? "#141414" : "#3a3a40"
                Text {
                    anchors.centerIn: parent
                    text: askButton.pad
                    color: "white"
                    font.pixelSize: 11
                    font.bold: true
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: askButton.text
                color: askButton.main ? "#141414" : "#eeeeee"
                font.pixelSize: 14
                font.bold: true
            }
        }
        MouseArea {
            id: askArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: askButton.clicked()
        }
    }


    YomitanOverlayFeeder {
        player: root
        subtitleItem: subtitleText
        mangaView: mangaView
        blocked: libraryView.visible || malView.visible || mangaListView.visible || menu.optionsOpen ||
                 (mangaView.visible && !mangaView.reader.visible) || root.ocrMode
    }

    /* Waits a moment before resuming so that a brief slip of the cursor off
     * the subtitles (which would pause/resume and clear the popup results)
     * does not interrupt lookups. */
    Timer {
        id: hoverResumeTimer
        interval: 350
        onTriggered: root.resumeAfterHoverPause()
    }

    onFileLoaded: {
        if (MementoSettings.searchHideMpvSubs)
        {
            root.controller.setSubtitleVisibility(false);
        }
    }

    Keys.onPressed: function(event) {
        if (root.ocrMode && event.key === Qt.Key_Escape)
        {
            root.cancelOcrMode();
            event.accepted = true;
            return;
        }
        /* ← →: seek by seconds or jump a subtitle line (Options > Behavior) */
        if ((event.key === Qt.Key_Left || event.key === Qt.Key_Right) &&
            event.modifiers === Qt.NoModifier)
        {
            const direction = event.key === Qt.Key_Left ? -1 : 1;
            if (WatchHistory.option("arrow-mode", "seconds") === "lines")
            {
                root.jumpLine(direction);
            }
            else
            {
                const seconds = Number(WatchHistory.option("arrow-seconds", 5));
                root.controller.command(["seek", String(direction * seconds), "exact"]);
            }
            event.accepted = true;
            return;
        }
        root.controller.sendKeyPress(event.key, event.modifiers);
    }

    onCursorPositionChanged: root.mouseMoved(root.cursorPosition.x, root.cursorPosition.y)

    onOscVisibilityChanged: {
        switch (root.oscVisibility)
        {
        case Player.OscAuto:
            interactiveTimer.restart();
            break;

        case Player.OscVisible:
            root.showOsc();
            break;

        case Player.OscHidden:
            root.hideOsc();
            break;
        }
    }

    Action {
        id: cycleOscVisibilityAction
        shortcut: MementoSettings.keybinds.profile?.oscVisibility
        onTriggered: {
            const oscVisibilityText = qsTr("OSC Visibility: %1");

            switch (root.oscVisibility)
            {
            case Player.OscAuto:
                root.oscVisibility = Player.OscVisible;
                root.controller.showText(oscVisibilityText.arg(qsTr("Visible")));
                break;

            case Player.OscVisible:
                root.oscVisibility = Player.OscHidden;
                root.controller.showText(oscVisibilityText.arg(qsTr("Hidden")));
                break;

            case Player.OscHidden:
                root.oscVisibility = Player.OscAuto;
                root.controller.showText(oscVisibilityText.arg(qsTr("Auto")));
                break;
            }
        }
    }

    /* Fork: passive log of clicks meant for Yomitan's popup that reached
     * Memento instead (an old, intermittent bug, seen windowed). Any press
     * while the popup is open is sent to the highlight helper, which
     * writes it to SinoSensei's data/vocab/click_failures.log; overHover
     * = the overlay said the cursor was over the popup, so the overlay
     * should have had the click. Its overlay.log has the clicks it did
     * get. No helper = nothing logged. */
    function logClickFailure(event) {
        if (!YomitanOverlay.active || !YomitanOverlay.popupOpen) {
            return;
        }
        const g = mouseArea.mapToGlobal(event.x, event.y);
        const win = root.Window.window;
        const xhr = new XMLHttpRequest();
        xhr.open("POST", "http://127.0.0.1:8766/clickfail");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({
            overPopup: YomitanOverlay.popupHover,
            overText: YomitanOverlay.hover,
            button: event.button,
            x: Math.round(g.x),
            y: Math.round(g.y),
            window: win ? ({ 2: "windowed", 3: "minimized", 4: "maximized", 5: "fullscreen" })[win.visibility] ?? String(win.visibility) : "?",
            windowRect: win ? [win.x, win.y, win.width, win.height] : [],
            builderOpen: overlayCardBuilder.visible,
            reviewOpen: root.reviewOpen,
            paused: root.state.pause
        }));
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        propagateComposedEvents: true
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        cursorShape: root.oscHovered ? Qt.ArrowCursor : cursorTimer.cursorShape
        enabled: !root.ocrMode

        onPositionChanged: function(event) {
            root.cursorPosition = Qt.point(event.x, event.y);
            event.accepted = false;
        }

        onPressed: function(event) {
            root.logClickFailure(event);
            root.controller.sendMouseButton(
                event.x,
                event.y,
                event.button,
                event.modifiers,
                true
            );
        }

        onReleased: function(event) {
            root.controller.sendMouseButton(
                event.x,
                event.y,
                event.button,
                event.modifiers,
                false
            );
        }

        onCanceled: root.controller.releaseMouseButtons()

        onClicked: function(event) {
            /* This hack makes it so keys are still handled and the player has focus */
            root.forceActiveFocus();
            root.focus = false;
            root.forceActiveFocus();

            definitionPopup.clearResults();
            event.accepted = false;
        }
    }

    /* This handler is needed because the itemCursor Items block
     * onPositionChanged in MouseArea */
    HoverHandler {
        id: hoverHandler

        readonly property point position: hoverHandler.point.position

        onPositionChanged: root.cursorPosition = Qt.point(position.x, position.y)
    }

    WheelHandler {
        enabled: !root.ocrMode
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) {
            root.controller.sendWheel(event.x, event.y, event.angleDelta);
        }
    }

    Timer {
        id: interactiveTimer
        interval: MementoSettings.behaviorOscDuration
        repeat: false
        running: false
        onTriggered: {
            if (!root.oscHovered && !definitionPopup.visible && !YomitanOverlay.popupOpen)
            {
                root.hideOsc();
            }
        }
    }

    MoveTimer {
        id: minMouseMoveTimer
        running: !root.ocrMode
        minMovement: MementoSettings.behaviorOscMinMove
        cursorPosition: root.cursorPosition
        onMouseMoved: {
            interactiveTimer.restart();
            /* Moving over the subtitles (to look words up) must not bring
             * the controls or the title up */
            if (!root.oscVisible &&
                    !subtitleHover.hovered &&
                    subtitleText.hoverIndex === -1)
            {
                root.showOsc();
            }
        }
    }

    CursorTimer {
        id: cursorTimer
        player: root
    }

    onOscHoveredChanged: {
        interactiveTimer.restart();
        cursorTimer.restart();
    }

    /* Inhibit the screensaver during playback */
    Screensaver {
        id: screensaver
    }
    onPauseChanged: {
        if (!root.state.pause)
        {
            root.hoverPaused = false;
            /* Playback resumed: Yomitan's popup goes, unless it's in use */
            if (YomitanOverlay.popupOpen && !YomitanOverlay.popupHover &&
                    Utils.modalDialogs === 0)
            {
                YomitanOverlay.closePopup();
            }
        }
        if (root.state.pause)
        {
            screensaver.uninhibit();
        }
        else
        {
            screensaver.inhibit(qsTr("Playing media"));
        }
    }

    /* Implements subtitle cursor show */
    Item {
        id: itemCursorSubtitleShow

        readonly property bool show: hoverCursorSubtitleShow.hovered ||
                                     subtitleHover.hovered ||
                                     subtitleText.hoverIndex !== -1 || // This prevents flashing on edges
                                     controlsHover.hovered ||
                                     YomitanOverlay.hover ||
                                     YomitanOverlay.popupHover ||
                                     YomitanOverlay.popupOpen

        anchors {
            left: root.left
            right: root.right
            bottom: root.bottom
        }
        height: root.height * 0.25
        focusPolicy: Qt.NoFocus
        visible: MementoSettings.behaviorSubtitleCursorShow

        HoverHandler {
            id: hoverCursorSubtitleShow
        }
    }

    /* Implements secondary subtitle cursor show */
    Item {
        id: itemCursorSecondarySubtitleShow

        readonly property bool show:
            hoverCursorSecondarySubtitleShow.hovered ||
            (!Features.isMacos && menu.anyHovered)

        anchors {
            left: root.left
            right: root.right
            top: root.top
        }
        height: root.height * 0.25
        focusPolicy: Qt.NoFocus
        visible: MementoSettings.behaviorSecondarySubtitleCursorShow

        HoverHandler {
            id: hoverCursorSecondarySubtitleShow
        }

        /**
         * Toggles secondary subtitle visibility.
         */
        function updateSeconarySubtitleVisibility() {
            if (itemCursorSecondarySubtitleShow.visible)
            {
                root.controller.setSecondarySubtitleVisibility(show);
            }
        }

        onShowChanged: updateSeconarySubtitleVisibility()
        onVisibleChanged: updateSeconarySubtitleVisibility()
    }

    Popup {
        id: definitionPopup

        property point cursorAtSearch: Qt.point(0, 0)
        property int lastHoverIndex: -1

        readonly property int playerWidth: root.width
        readonly property int playerHeight: root.height
        readonly property bool paused: root.state.pause
        readonly property real position: controls.position

        readonly property bool shouldOpen: dictionarySearch.terms.length > 0 || dictionarySearch.kanji

        x: {
            let idealPosition = cursorAtSearch.x - (width / 2);
            idealPosition = Math.max(idealPosition, 0);
            idealPosition = Math.min(idealPosition, root.width - width);
            return idealPosition;
        }
        y: {
            let idealPosition = subtitleText.y - height;
            if (idealPosition < 0)
            {
                idealPosition = subtitleText.y + subtitleText.height;
            }
            return idealPosition;
        }
        width: MementoSettings.interfacePopupWidth
        height: MementoSettings.interfacePopupHeight
        closePolicy: Popup.NoAutoClose

        /* Yomitan-like frame: no thick style padding, a 1 px grey border
         * against the dark background, rounded corners, and a light glow
         * outside that fades over 12 px (values sampled from Yomitan). */
        padding: 0
        topInset: 0
        bottomInset: 0
        leftInset: 0
        rightInset: 0
        background: Item {
            Repeater {
                /* Glow strength 1 px outside the border, 2 px, ... 12 px */
                model: [0.23, 0.19, 0.156, 0.12, 0.09, 0.071, 0.05, 0.036, 0.024, 0.018, 0.01, 0.006]
                Rectangle {
                    required property int index
                    required property real modelData
                    anchors.fill: parent
                    anchors.margins: -(index + 1)
                    radius: 8 + index + 1
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, modelData)
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: PopupPalette.window
            }
        }

        onShouldOpenChanged: definitionPopup.shouldOpen ? definitionPopup.open() : definitionPopup.close()
        onOpened: {
            const popupFits = x >= 0 &&
                            y >= 0 &&
                            x + width <= parent.width &&
                            y + height <= parent.height;
            if (!popupFits)
            {
                definitionPopup.close();
            }
        }
        onClosed: {
            definitionPopup.clearResults();
            interactiveTimer.restart();
            hoverResumeTimer.restart();
        }

        onPlayerWidthChanged: definitionPopup.clearResults()
        onPlayerHeightChanged: definitionPopup.clearResults()
        onPausedChanged: {
            /* The pause that hovering the subtitles started is expected: it
             * must not wipe the search that same hover just began. */
            if (root.state.pause && root.hoverPaused)
            {
                return;
            }
            definitionPopup.clearResults();
        }
        onPositionChanged: {
            /* The video was still moving when the hover pause was sent, so
             * the slider ticks once more right after it. Ignore that tick. */
            if (root.hoverPaused && Date.now() - root.hoverPauseTime < 600)
            {
                return;
            }
            definitionPopup.clearResults();
        }

        Rectangle {
            id: dictionaryBorderRectangle
            anchors.fill: parent
            color: "transparent"
            radius: 8
            border.color: "#57575f"
            border.width: 1

            HoverHandler {
                id: popupHover
                onHoveredChanged: hovered ? popupLeaveTimer.stop() : popupLeaveTimer.restart()
            }

            DefinitionPage {
                id: definitionPage
                anchors.fill: parent
                /* 3 px keeps the page's square corners inside the rounded border */
                anchors.margins: 3
                search: dictionarySearch

                /**
                 * Selects the longest cloze match or clears the selection on clear.
                 */
                function updateSelection() {
                    if (dictionarySearch.terms.length === 0 &&
                        dictionarySearch.kanji === null)
                    {
                        subtitleText.clearSelection();
                        return;
                    }
                    let selectionLength = 0;
                    if (dictionarySearch.terms.length > 0)
                    {
                        selectionLength =
                            dictionarySearch.terms[0].clozeBody.length;
                    }
                    else if (dictionarySearch.kanji !== null)
                    {
                        selectionLength = 1;
                    }
                    subtitleText.select(
                                subtitleText.hoverIndex,
                                subtitleText.hoverIndex + selectionLength);
                }

                onClosePressed: definitionPopup.clearResults()

                Connections {
                    target: dictionarySearch

                    function onKanjiChanged() {
                        definitionPage.updateSelection();
                    }

                    function onTermsChanged() {
                        definitionPage.updateSelection();
                    }
                }
            }
        }

        DictionarySearch {
            id: dictionarySearch
        }

        Timer {
            id: definitionPopupTimer
            interval: MementoSettings.searchDelay
            running: false
            repeat: false
            onTriggered: {
                if (subtitleText.hoverIndex !== definitionPopup.lastHoverIndex)
                {
                    return;
                }
                else if (!root.state.pause)
                {
                    return;
                }

                Qt.callLater(definitionPopup.search, subtitleText.hoverIndex);
            }
        }

        /**
         * Starts the search timer and sets start state.
         */
        function startSearchTimer() {
            if (subtitleText.hoverIndex === definitionPopup.lastHoverIndex)
            {
                return;
            }
            definitionPopup.lastHoverIndex = subtitleText.hoverIndex;
            if (subtitleText.hoverIndex < 0)
            {
                return;
            }
            else if (!root.state.pause &&
                     !root.hoverPaused &&
                     !MementoSettings.searchPauseOnHover)
            {
                /* Not paused and not about to be paused by the hover itself.
                 * (The hover pause may start just after this index change,
                 * so the setting is checked too, not only hoverPaused.) */
                return;
            }
            definitionPopupTimer.restart();
        }

        /**
         * Executes a search using the hover index of the subtitle text.
         * @param index The index into the subtitle text to search.
         */
        function search(index) {
            if (index < 0 || index >= subtitleText.text.length)
            {
                return;
            }

            definitionPopup.cursorAtSearch = root.cursorPosition;
            definitionPage.resetStack();

            const text = subtitleText.text;
            const query = text.substring(index);
            dictionarySearch.searchTerms(query, text, index);
            dictionarySearch.searchKanji(text.charAt(index), text, index);
        }

        /**
         * Clears search results.
         */
        function clearResults() {
            definitionPopup.lastHoverIndex = -1;
            definitionPage.resetStack();
            dictionarySearch.clearResults();
        }
    }

    TogglLogger {
        id: togglLogger
        player: root
    }

    PadNavigator {
        id: padNavigator
        player: root
        library: libraryView
        animeList: malView
        mangaViews: [mangaView, mangaListView]
    }

    /* Xbox-style controller: A play/pause, left/right seek, LB/RB previous/
     * next subtitle line, up/down volume, Start fullscreen, Back library.
     * In the library the D-pad moves, A opens, B goes back. The log prompt
     * gets the buttons first while it is open. */
    Connections {
        target: Gamepad
        function onButtonPressed(name) {
            if (togglLogger.handleGamepad(name))
                return;
            /* After an episode: A = review now, B = later */
            if (reviewAsk.opened) {
                if (name === "a")
                    reviewAsk.now();
                else if (name === "b")
                    reviewAsk.later();
                return;
            }
            /* Library, Anime list and dialogs (manga is left out) */
            if (padNavigator.handle(name))
                return;
            if (Utils.modalDialogs > 0)
                return;
            switch (name) {
            case "back":
                libraryView.open();
                break;
            case "a":
                if (root.state.pause)
                    root.controller.play();
                else
                    root.controller.pause();
                break;
            case "left":
            case "right": {
                const seconds = Number(WatchHistory.option("arrow-seconds", 5));
                const direction = name === "left" ? -1 : 1;
                root.controller.command(["seek", String(direction * seconds), "exact"]);
                root.showOsc();
                break;
            }
            case "lb":
                root.jumpLine(-1);
                break;
            case "rb":
                root.jumpLine(1);
                break;
            case "up":
            case "down": {
                const step = name === "up" ? 5 : -5;
                const volume = Math.max(0, Math.min(100, Math.round(root.state.volume) + step));
                root.controller.setVolume(volume);
                root.showOsc();
                break;
            }
            case "start":
                root.controller.setFullscreen(!root.state.fullscreen);
                break;
            case "x":
            case "y":
                /* osd-msg: mpv shows "Sub delay: -100 ms" itself. Through the
                 * client API, show-text does not expand ${sub-delay}. */
                root.controller.command(["osd-msg", "add", "sub-delay", name === "x" ? "-0.1" : "0.1"]);
                break;
            }
        }
    }

    SubMatcher {
        id: subMatcher
        player: root
    }

    WatchTracker {
        id: watchTracker
        player: root
    }

    PauseInfo {
        id: pauseInfo
        player: root
        subtitleItem: subtitleText
        blocked: subtitleHover.hovered ||
                 subtitleText.hoverIndex !== -1 ||
                 subtitleText.selectionStart !== -1 ||
                 definitionPopup.visible ||
                 YomitanOverlay.hover ||
                 YomitanOverlay.popupHover ||
                 YomitanOverlay.popupOpen ||
                 root.reviewOpen
    }

    /* Netflix-style bottom fade behind the controls. It is drawn here,
     * under the subtitles (not inside PlayerControls, which sits above
     * them), so it can fade out smoothly over the picture above the
     * controls without dimming any subtitle line. The bottom 100 px (the
     * controls) keep the old darkness so icons, title and time stay
     * readable; above that it eases out to nothing with no edge. Shown and
     * faded together with the controls. */
    Rectangle {
        id: controlsShade
        readonly property real controlsHeight: controls.height
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: controlsShade.controlsHeight + 200
        visible: controls.visible && MementoSettings.searchNetflixControls
        opacity: controls.opacity
        /* One smooth curve over the whole height (alpha = 230 * t^2.2,
         * t = 0 at the top), so there is no edge or band anywhere: clear at
         * the top, about the old darkness through the controls (old: #40 at
         * the playbar, #99, #E6 at the bottom) */
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00000000" }
            GradientStop { position: 0.1; color: "#01000000" }
            GradientStop { position: 0.2; color: "#07000000" }
            GradientStop { position: 0.3; color: "#10000000" }
            GradientStop { position: 0.4; color: "#1f000000" }
            GradientStop { position: 0.5; color: "#32000000" }
            GradientStop { position: 0.6; color: "#4b000000" }
            GradientStop { position: 0.7; color: "#69000000" }
            GradientStop { position: 0.8; color: "#8d000000" }
            GradientStop { position: 0.9; color: "#b6000000" }
            GradientStop { position: 1.0; color: "#e6000000" }
        }
    }

    SubtitleText {
        id: subtitleText

        readonly property var regexFilter: Utils.safeRegex(MementoSettings.searchRemoveRegex, "g")

        /**
         * Toggles mpv subtitles if searchHideMpvSubs is enabled.
         */
        function toggleMpvSubs() {
            if (!MementoSettings.searchHideMpvSubs)
            {
                return;
            }
            root.controller.setSubtitleVisibility(!subtitleText.visible);
        }

        anchors {
            horizontalCenter: root.horizontalCenter
            bottom: root.bottom

            /* Makes sure UI elements don't obscure the subtitles or that they go offscreen */
            bottomMargin: {
                let minValue = controls.visible ? controls.height : 0;
                let maxValue = root.height - subtitleText.height;
                if (!Features.isMacos && menu.visible)
                {
                    maxValue -= menu.height;
                }
                let margin = root.height * MementoSettings.interfaceSubtitleOffset;
                margin = Math.max(margin, minValue);
                margin = Math.min(margin, maxValue);
                return margin;
            }
        }

        /* Prevents text from being wider than the window */
        transformOrigin: Item.Bottom
        scale: subtitleText.width > root.width ? (root.width / subtitleText.width) : 1.0

        font.family: MementoSettings.interfaceSubtitleFont.family
        font.bold: MementoSettings.interfaceSubtitleFont.bold
        font.italic: MementoSettings.interfaceSubtitleFont.italic
        font.underline: MementoSettings.interfaceSubtitleFont.underline
        font.pixelSize: root.height * MementoSettings.interfaceSubtitleScale
        font.weight: MementoSettings.interfaceSubtitleFont.weight
        font.overline: MementoSettings.interfaceSubtitleFont.overline
        font.strikeout: MementoSettings.interfaceSubtitleFont.strikeout
        font.letterSpacing: MementoSettings.interfaceSubtitleFont.letterSpacing
        font.wordSpacing: MementoSettings.interfaceSubtitleFont.wordSpacing
        font.kerning: MementoSettings.interfaceSubtitleFont.kerning
        font.preferShaping: MementoSettings.interfaceSubtitleFont.preferShaping
        font.hintingPreference: MementoSettings.interfaceSubtitleFont.hintingPreference
        font.styleName: MementoSettings.interfaceSubtitleFont.styleName

        color: MementoSettings.interfaceSubtitleColor
        background: MementoSettings.interfaceSubtitleBackground
        stroke: MementoSettings.interfaceSubtitleStrokeColor
        strokeSize: MementoSettings.interfaceSubtitleStroke
        lineSpacing: MementoSettings.interfaceSubtitleLineSpacing
        furiganaRatio: MementoSettings.interfaceSubtitleFuriganaRatio

        text: {
            /* Implements regex filtering */
            let text = root.state.subtitle.text.replace(subtitleText.regexFilter, "");
            /* Implements replace new lines */
            if (MementoSettings.searchReplaceNewlines)
            {
                text = text.replace(/\n/g, MementoSettings.searchReplaceNewlinesWith);
            }
            return text;
        }

        visible: {
            if (root.ocrMode)
            {
                return false;
            }

            /* Implement unconditional hiding of subtitles */
            if (!menu.showSubtitles)
            {
                return false;
            }

            /* Implement hide Memento subtitles while playing media */
            if (MementoSettings.searchHideSubs && !root.state.pause)
            {
                return false;
            }

            /* Implements subtitle cursor show */
            if (MementoSettings.behaviorSubtitleCursorShow)
            {
                return itemCursorSubtitleShow.show;
            }

            return true;
        }

        /* Implements hide mpv subtitles */
        onVisibleChanged: subtitleText.toggleMpvSubs()
        Connections {
            target: MementoSettings
            function onSearchHideMpvSubsChanged() {
                subtitleText.toggleMpvSubs();
            }
        }

        Clipboard {
            id: clipboard
        }
        onDoubleClicked: clipboard.setText(text)

        HoverHandler {
            id: subtitleHover

            /* Auto pause on hover (and resume on leaving): see
             * root.onTextHoveredChanged, which also covers the overlay */
        }

        /* Implement searching (Yomitan does it while the overlay runs) */
        onHoverIndexChanged: {
            if (YomitanOverlay.active)
            {
                return;
            }
            switch (MementoSettings.searchMethod)
            {
            case MementoSetting.SearchMethodHover:
                definitionPopup.startSearchTimer();
                break;

            case MementoSetting.SearchMethodModifier:
                if (KeyTracker.modifierHeld(MementoSettings.searchModifier))
                {
                    Qt.callLater(definitionPopup.search, subtitleText.hoverIndex);
                }
                break;
            }
        }
        onMiddleClicked: {
            if (MementoSettings.searchMiddleMouseScan && !YomitanOverlay.active)
            {
                Qt.callLater(definitionPopup.search, subtitleText.hoverIndex);
            }
        }

        Connections {
            target: KeyTracker
            function onModifiersChanged() {
                if (MementoSettings.searchMethod === MementoSetting.SearchMethodModifier &&
                        !YomitanOverlay.active &&
                        subtitleHover.hovered &&
                        KeyTracker.modifierHeld(MementoSettings.searchModifier))
                {
                    Qt.callLater(definitionPopup.search, subtitleText.hoverIndex);
                }
            }
        }
    }

    PlayerTitle {
        id: playerTitle
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
        }
        player: root
        controls: controls
        menu: menu
    }

    PlayerMenu {
        id: menu
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
        }
        visible: Features.isMacos
        player: root

        OpacityAnimator on opacity {
            id: menuFadeIn
            to: 1
            duration: Math.max(MementoSettings.behaviorOscFadeDuration, 1)
            running: false
            onStarted: menu.visible = true
        }

        OpacityAnimator on opacity {
            id: menuFadeOut
            to: 0
            duration: Math.max(MementoSettings.behaviorOscFadeDuration, 1)
            running: false
            onFinished: menu.visible = false
        }

        onOcrModeRequested: root.startOcrMode()
    }

    PlayerControls {
        id: controls
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: false
        player: root

        OpacityAnimator on opacity {
            id: controlsFadeIn
            to: 1
            duration: Math.max(MementoSettings.behaviorOscFadeDuration, 1)
            running: false
            onStarted: controls.visible = true
        }

        OpacityAnimator on opacity {
            id: controlsFadeOut
            to: 0
            duration: Math.max(MementoSettings.behaviorOscFadeDuration, 1)
            running: false
            onFinished: controls.visible = false
        }

        HoverHandler {
            id: controlsHover
        }
    }

    PlayerOcrOverlay {
        id: ocrOverlay
        player: root
        onHideOscRequested: {
            definitionPopup.clearResults();
            interactiveTimer.stop();
            root.hideOsc(true);
        }
        onModeChanged: (enabled) => root.ocrMode = enabled
        onRestoreOscRequested: {
            if (root.oscVisibility === Player.OscVisible)
            {
                root.showOsc();
            }
            else
            {
                interactiveTimer.restart();
            }
        }
        onShowTextRequested: (text) => root.controller.showText(text)
        onTextRecognized: (text) => root.auxiliarySearchRequested(text)
    }

    /* Covers everything else while open */
    LibraryView {
        id: libraryView
        anchors.fill: parent
        player: root
    }

    /* Your MyAnimeList list */
    MalView {
        id: malView
        anchors.fill: parent
        player: root
    }

    MangaView {
        id: mangaView
        anchors.fill: parent
        player: root
    }

    MangaListView {
        id: mangaListView
        anchors.fill: parent
        player: root
    }

    MangaToggl {
        id: mangaToggl
    }
}
