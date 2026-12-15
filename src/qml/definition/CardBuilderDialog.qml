import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Ripose.Memento

/**
 * Dialog shown before a term is added to Anki. Lets the user add the previous
 * or next subtitle line to the sentence and trim the audio on a waveform.
 *
 * On accept the chosen sentence and audio range are stored in AnkiClient, to be
 * used by the next AnkiClient.addNote(term). The caller does the adding.
 */
Dialog {
    id: root

    /* Fork: reviewing held cards. queueCards = the cards of this review
     * (list on the left), queueIndex = the one shown. The card isn't in
     * Anki yet: Enter saves it (the caller adds it), Del drops it, Esc
     * ends the review and the rest keep waiting. */
    property var queueCards: null
    property int queueIndex: -1
    readonly property bool queueMode: root.queueCards !== null
    signal reviewBare()
    signal reviewDelete()
    signal reviewSelect(string id)
    signal reviewClose()

    function queueStep(step) {
        if (!root.queueMode || root.queueCards.length < 2) {
            return;
        }
        const next = (root.queueIndex + step + root.queueCards.length) % root.queueCards.length;
        root.reviewSelect(root.queueCards[next].id);
    }

    /* Waveform bars asked from the backend */
    readonly property int bins: 480

    /* Seconds of extra audio drawn on each side of the selected range */
    readonly property real margin: 3.0

    /* Smallest allowed length of the selected audio */
    readonly property real minLength: 0.2

    /* Size of the nudge buttons in seconds */
    readonly property real nudge: 0.05

    property Term term: null

    /* Fork (Yomitan overlay): headword shown when there is no Term (the
     * card was added by Yomitan) */
    property string headwordText: ""

    /* Rows of the first and last subtitle line in the sentence */
    property int firstRow: -1
    property int lastRow: -1
    property int rowCount: 0

    /* Profile padding, used for the starting range */
    property real padStart: 0
    property real padEnd: 0

    /* Selected audio range in seconds of the video */
    property real selStart: 0
    property real selEnd: 0

    /* The waveform window: video time of its left edge, its length, its bars */
    property real windowStart: 0
    property real windowLength: 1
    property var peaks: []
    property string clipUrl: ""
    property bool loading: false
    property string audioError: ""

    /* Bumped on every clip request so late answers can be ignored */
    property int clipRequest: 0

    readonly property bool canAddPrevious: root.firstRow > 0
    readonly property bool canAddNext: root.lastRow >= 0 && root.lastRow < root.totalRows - 1

    /* Fork: with an embedded subtitle track Memento only lists the lines
     * played so far (after a resume or a seek the lines around the hovered
     * one can be missing). The highlight helper reads the whole track from
     * the file (POST /track); its lines fill the gaps in Memento's list,
     * which then becomes mergedRows. Set with useTrack() before opening;
     * no track or no helper = Memento's list as before. */
    property string trackFile: ""
    property int trackStream: -1
    property real trackDelay: 0
    property var mergedRows: null
    property int trackRequest: 0
    readonly property int totalRows: root.mergedRows ? root.mergedRows.length : root.rowCount

    /* The embedded track playing in a player state (its index among the
     * file's own subtitle streams; mpv lists those first, in file order),
     * or none for an external file */
    function useTrack(state) {
        root.trackFile = "";
        root.trackStream = -1;
        root.trackDelay = 0;
        if (!state) {
            return;
        }
        const tracks = state.subtitleTracks;
        let index = 0;
        for (let i = 0; i < tracks.length; ++i) {
            if (tracks[i].id === state.sid) {
                if (!tracks[i].external) {
                    root.trackFile = state.path || "";
                    root.trackStream = index;
                    root.trackDelay = state.subtitle ? state.subtitle.delay : 0;
                }
                return;
            }
            if (!tracks[i].external) {
                ++index;
            }
        }
    }

    /* Merges the file's lines into Memento's list, keeping the chosen
     * lines chosen */
    function loadTrackLines() {
        root.mergedRows = null;
        const request = ++root.trackRequest;
        if (root.trackStream < 0 || root.trackFile.length === 0 || root.rowCount === 0) {
            return;
        }
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || request !== root.trackRequest ||
                xhr.status !== 200 || !root.visible || root.mergedRows !== null) {
                return;
            }
            let fileLines = [];
            try {
                fileLines = JSON.parse(xhr.responseText).lines || [];
            } catch (e) {
                return;
            }
            if (fileLines.length === 0) {
                return;
            }
            /* Memento's own lines stay as they are (same text as before);
             * a file line is added when no listed line starts at its time */
            const rows = [];
            for (let i = 0; i < root.rowCount; ++i) {
                const line = AnkiClient.cardBuilderLine(i);
                if (line.start !== undefined) {
                    rows.push({ text: line.text ?? "", start: line.start, end: line.end, own: i });
                }
            }
            const listed = rows.map(r => r.start);
            for (const line of fileLines) {
                const start = line.start + root.trackDelay;
                if (!listed.some(t => Math.abs(t - start) < 0.06)) {
                    rows.push({ text: line.text, start: start, end: line.end + root.trackDelay, own: -1 });
                }
            }
            rows.sort((x, y) => x.start - y.start);
            /* Same lines chosen, at their new row numbers */
            const rowOf = own => rows.findIndex(r => r.own === own);
            const first = rowOf(root.firstRow);
            const last = rowOf(root.lastRow);
            const origFirst = rowOf(root.origFirst);
            const origLast = rowOf(root.origLast);
            if (first < 0 || last < 0 || origFirst < 0 || origLast < 0) {
                return;
            }
            root.mergedRows = rows;
            root.firstRow = first;
            root.lastRow = last;
            root.origFirst = origFirst;
            root.origLast = origLast;
        };
        xhr.open("POST", "http://127.0.0.1:8766/track");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({ file: root.trackFile, stream: root.trackStream }));
    }

    /* A line by row: the merged list once there is one, else Memento's */
    function lineAt(row) {
        if (root.mergedRows) {
            return row >= 0 && row < root.mergedRows.length ? root.mergedRows[row] : {};
        }
        return AnkiClient.cardBuilderLine(row);
    }

    /* The line(s) the word was found in: always on the card */
    property int origFirst: -1
    property int origLast: -1

    /* Hand-edited sentence (Edit text) instead of the joined lines */
    property bool editing: false

    /* Delete card (Yomitan overlay: the card already exists in Anki) */
    property bool deleting: false
    property string deleteError: ""

    /* Rows shown in the line list: one greyed line on each side */
    readonly property var shownRows: {
        const rows = [];
        if (root.firstRow < 0) {
            return rows;
        }
        const from = Math.max(0, root.firstRow - 1);
        const to = Math.min(root.totalRows - 1, root.lastRow + 1);
        for (let r = from; r <= to; ++r) {
            rows.push(r);
        }
        return rows;
    }

    /* The sentence put on the card */
    /* The card's sentence on one line (user's choice: no stacked rows):
     * a subtitle's own row breaks are dropped, separate lines are joined
     * with a full-width space */
    function flatLine(text) {
        return String(text ?? "").replace(/[ \t]*\n[ \t]*/g, "");
    }

    function joinedText() {
        const lines = [];
        for (let i = root.firstRow; i <= root.lastRow; ++i) {
            const text = root.flatLine(root.lineText(i));
            if (text.length > 0) {
                lines.push(text);
            }
        }
        return lines.join("\u3000");
    }

    function headword() {
        return root.term ? root.term.expression : root.headwordText;
    }

    /* Line text for the list, the word underlined in the line it was
     * looked up in (not in the other lines: a one-kana word would mark
     * whatever kana matches first there) */
    function lineMarkup(text, underline) {
        const esc = function(t) {
            return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        };
        const word = root.headword();
        const at = underline && word && word.length > 0 ? text.indexOf(word) : -1;
        if (at < 0) {
            return esc(text);
        }
        return esc(text.substring(0, at)) + "<u>" + esc(word) + "</u>" +
               esc(text.substring(at + word.length));
    }

    function timeToX(time) {
        return (time - root.windowStart) / root.windowLength * waveform.width;
    }

    function xToTime(x) {
        const clamped = Math.max(0, Math.min(waveform.width, x));
        return root.windowStart + clamped / waveform.width * root.windowLength;
    }

    function lineText(row) {
        const line = root.lineAt(row);
        return line && line.text ? line.text : "";
    }

    /**
     * Fork: opens the dialog for a card Yomitan added (no Term).
     * @return See openFor.
     */
    function openForHeadword(text) {
        root.headwordText = text;
        return root.openFor(null);
    }

    /**
     * Opens the dialog for the current term.
     *
     * @return true if the dialog was opened, false if there are no subtitle
     * lines to build from (the caller should add the card directly).
     */
    function openFor(term) {
        const info = AnkiClient.cardBuilderStart();
        if (!info.available) {
            return false;
        }

        root.term = term;
        root.editing = false;
        root.deleting = false;
        root.deleteError = "";
        root.padStart = info.padStart ?? 0;
        root.padEnd = info.padEnd ?? 0;
        root.rowCount = info.count ?? 0;
        root.firstRow = info.first;
        root.lastRow = info.last;
        root.origFirst = info.first;
        root.origLast = info.last;
        root.loadTrackLines();

        sentenceArea.text = root.joinedText();

        root.resetTrim(true);
        root.open();
        return true;
    }

    /**
     * Sets the audio range to the lines currently in the sentence (plus the
     * profile padding) and loads the waveform around it.
     */
    function resetTrim(reload) {
        const first = root.lineAt(root.firstRow);
        const last = root.lineAt(root.lastRow);
        root.selStart = Math.max(0, first.start - root.padStart);
        root.selEnd = last.end + root.padEnd;
        if (reload) {
            root.loadClip();
        }
    }

    function loadClip() {
        const request = ++root.clipRequest;
        root.loading = true;
        root.audioError = "";
        const from = Math.max(0, root.selStart - root.margin);
        AnkiClient.cardBuilderClip(from, root.selEnd + root.margin, root.bins).then(function(result) {
            if (request !== root.clipRequest) {
                return;
            }
            root.loading = false;
            if (!result.success) {
                root.audioError = qsTr("Could not read the audio");
                root.peaks = [];
                root.clipUrl = "";
                return;
            }
            root.windowStart = result.start;
            root.windowLength = Math.max(0.1, result.duration);
            root.peaks = result.peaks;
            root.clipUrl = result.url;
            root.selStart = Math.max(root.windowStart, root.selStart);
            root.selEnd = Math.min(root.windowStart + root.windowLength, root.selEnd);
        });
    }

    function addPreviousLine() {
        if (!root.canAddPrevious) {
            return;
        }
        root.firstRow -= 1;
        sentenceArea.text = root.joinedText();
        const line = root.lineAt(root.firstRow);
        root.selStart = Math.max(0, line.start - root.padStart);
        root.loadClip();
    }

    function addNextLine() {
        if (!root.canAddNext) {
            return;
        }
        root.lastRow += 1;
        sentenceArea.text = root.joinedText();
        const line = root.lineAt(root.lastRow);
        root.selEnd = line.end + root.padEnd;
        root.loadClip();
    }

    /* Takes back an added line (only at the ends, never the word's own line) */
    function removeFirstLine() {
        if (root.firstRow >= root.origFirst) {
            return;
        }
        root.firstRow += 1;
        sentenceArea.text = root.joinedText();
        const line = root.lineAt(root.firstRow);
        root.selStart = Math.max(0, line.start - root.padStart);
        root.loadClip();
    }

    function removeLastLine() {
        if (root.lastRow <= root.origLast) {
            return;
        }
        root.lastRow -= 1;
        sentenceArea.text = root.joinedText();
        const line = root.lineAt(root.lastRow);
        root.selEnd = line.end + root.padEnd;
        root.loadClip();
    }

    /* One AnkiConnect call from QML (Memento's C++ has no delete) */
    function ankiCall(action, params, done) {
        const profile = AnkiConfig.profile;
        const host = profile && profile.hostname ? profile.hostname : "http://localhost";
        const port = profile && profile.port ? profile.port : "8765";
        const body = { action: action, version: 6, params: params };
        if (profile && profile.useApiKey) {
            body.key = profile.apiKey;
        }
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            let reply = null;
            try {
                reply = JSON.parse(xhr.responseText);
            } catch (e) {
                done(null, qsTr("AnkiConnect did not answer"));
                return;
            }
            done(reply.result, reply.error);
        };
        xhr.open("POST", host + ":" + port);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify(body));
    }

    /**
     * Fork: deletes the card Yomitan just added. Only the newest note added
     * since the moment it was made (same rule as filling it), and only when
     * one of its fields holds the word; otherwise nothing is deleted.
     */
    function deleteCard() {
        if (root.deleting) {
            return;
        }
        root.deleting = true;
        root.deleteError = "";
        const sinceMs = Number(root.noteTime ?? 0);
        const word = root.headword();
        const fail = function(error) {
            root.deleting = false;
            root.deleteError = error;
        };
        root.ankiCall("findNotes", { query: "added:1" }, function(ids, error) {
            if (error || !ids) {
                fail(qsTr("Not deleted: %1").arg(error || qsTr("no reply")));
                return;
            }
            const floor = sinceMs > 0 ? sinceMs - 10000 : Date.now() - 120000;
            let newest = 0;
            for (const id of ids) {
                if (id > newest && id >= floor) {
                    newest = id;
                }
            }
            if (newest === 0) {
                fail(qsTr("Not deleted: the new card wasn't found"));
                return;
            }
            root.ankiCall("notesInfo", { notes: [newest] }, function(info, error) {
                const note = info && info.length > 0 ? info[0] : null;
                let matches = false;
                if (note && note.fields) {
                    for (const name in note.fields) {
                        const value = String(note.fields[name].value).replace(/<[^>]*>/g, "");
                        if (word.length > 0 && value.indexOf(word) >= 0) {
                            matches = true;
                            break;
                        }
                    }
                }
                if (error || !matches) {
                    fail(qsTr("Not deleted: the newest card isn't this word"));
                    return;
                }
                root.ankiCall("deleteNotes", { notes: [newest] }, function(result, error) {
                    if (error) {
                        fail(qsTr("Not deleted: %1").arg(error));
                        return;
                    }
                    root.deleting = false;
                    root.forgetMined(root.headword());
                    AnkiClient.clearCardBuilderOverride();
                    root.close();
                });
            });
        });
    }

    /* The highlight helper marked the word learning when Yomitan added the
     * card: take that back (no helper running = nothing to do) */
    function forgetMined(word) {
        if (!word) {
            return;
        }
        const xhr = new XMLHttpRequest();
        xhr.open("POST", "http://127.0.0.1:8766/unmined");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({ word: word }));
    }

    function setStart(time) {
        root.selStart = Math.max(root.windowStart, Math.min(time, root.selEnd - root.minLength));
    }

    function setEnd(time) {
        root.selEnd = Math.min(root.windowStart + root.windowLength, Math.max(time, root.selStart + root.minLength));
    }

    /* Video time of the moving playhead, or -1 when nothing is playing */
    property real playPos: -1

    function stopPlayhead() {
        playheadAnimation.stop();
        root.playPos = -1;
    }

    function startPlayhead(from, to) {
        playheadAnimation.stop();
        root.playPos = from;
        playheadAnimation.from = from;
        playheadAnimation.to = to;
        playheadAnimation.duration = Math.max(1, (to - from) * 1000);
        playheadAnimation.start();
    }

    function playRange() {
        const from = root.selStart;
        const to = root.selEnd;
        AnkiClient.cardBuilderClip(from, to, 1).then(function(result) {
            if (result.success) {
                AudioPlayer.play(result.url);
                root.startPlayhead(from, to);
            }
        });
    }

    function playFull() {
        if (root.clipUrl.length > 0) {
            AudioPlayer.play(root.clipUrl);
            root.startPlayhead(root.windowStart, root.windowStart + root.windowLength);
        }
    }

    NumberAnimation {
        id: playheadAnimation
        target: root
        property: "playPos"
        easing.type: Easing.Linear
        onFinished: root.playPos = -1
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    modal: true
    width: Math.min(root.queueMode ? 980 : 760, parent.width - 40)
    padding: 20
    topPadding: 18
    /* Esc and Enter are handled below */
    closePolicy: Popup.NoAutoClose

    /* Set when the card is accepted: its text, and the line(s) that were
     * showing when the builder opened (a held card's sentence field is
     * matched against them before it goes to Anki) */
    property string acceptedText: ""
    property string originalText: ""
    onAccepted: {
        root.acceptedText = root.editing ? root.flatLine(sentenceArea.text) : root.joinedText();
        const original = [];
        for (let i = root.origFirst; i >= 0 && i <= root.origLast; ++i) {
            original.push(root.lineText(i));
        }
        root.originalText = original.join("\n");
        AnkiClient.setCardBuilderOverride(root.acceptedText, root.selStart, root.selEnd);
    }
    onRejected: AnkiClient.clearCardBuilderOverride()
    /* Counted by visibility, which is always balanced (aboutToShow/closed
     * can get out of step and leave the overlay hidden for good) */
    onVisibleChanged: Utils.modalDialogs = Math.max(0, Utils.modalDialogs + (visible ? 1 : -1))
    onClosed: root.stopPlayhead()

    /* App colours: red = selection/main, green = add */
    readonly property color accent: "#e5383b"
    readonly property color addColor: "#27ae4b"
    readonly property color cancelColor: "#d9363e"

    /* Yomitan overlay: the card already exists, so the red button deletes
     * it; Memento's own popup: nothing is added yet, so it just cancels */
    readonly property bool cardExists: root.term === null && !root.queueMode

    Shortcut {
        sequence: "Escape"
        enabled: root.opened && !root.deleting
        /* While editing the text, Esc only leaves the text box (it must
         * not delete the card by accident) */
        onActivated: {
            if (root.editing) {
                root.editing = false;
            } else if (root.queueMode) {
                root.reviewClose();
            } else if (root.cardExists) {
                root.deleteCard();
            } else {
                root.reject();
            }
        }
    }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: root.opened && !root.editing && !root.loading && !root.deleting
        onActivated: root.accept()
    }
    /* Review: Del drops the card, up/down move through the list */
    Shortcut {
        sequence: "Delete"
        enabled: root.opened && root.queueMode && !root.editing
        onActivated: root.reviewDelete()
    }
    Shortcut {
        sequence: "Up"
        enabled: root.opened && root.queueMode && !root.editing
        onActivated: root.queueStep(-1)
    }
    Shortcut {
        sequence: "Down"
        enabled: root.opened && root.queueMode && !root.editing
        onActivated: root.queueStep(1)
    }

    Overlay.modal: Rectangle {
        color: "#99000000"
    }

    /* The Windows 11 style draws dialogs bigger than their content (room
     * for its shadow): without this the box had ~32 px of empty edge */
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

    header: null

    /* Small rounded grey button */
    component PillButton: Button {
        id: pill
        focusPolicy: Qt.NoFocus
        leftPadding: 12
        rightPadding: 12
        topPadding: 5
        bottomPadding: 5
        background: Rectangle {
            radius: height / 2
            color: pill.down ? "#3a3a40" : (pill.hovered ? "#323238" : "#26262b")
            opacity: pill.enabled ? 1 : 0.4
        }
        contentItem: Label {
            text: pill.text
            color: "#d6d6db"
            font.pixelSize: 12
            horizontalAlignment: Label.AlignHCenter
            verticalAlignment: Label.AlignVCenter
        }
    }

    /* Big bottom button: solid fill, or outlined when outline is set */
    component BigButton: Button {
        id: big
        property color fill: "#27ae4b"
        property bool outline: false
        property string keyHint: ""
        focusPolicy: Qt.NoFocus
        topPadding: 10
        bottomPadding: 10
        leftPadding: 18
        rightPadding: 18
        background: Rectangle {
            radius: 10
            color: big.outline ? "transparent" :
                   (big.down ? Qt.darker(big.fill, 1.15) : (big.hovered ? Qt.lighter(big.fill, 1.1) : big.fill))
            border.width: big.outline ? 1.5 : 0
            border.color: big.fill
            opacity: big.enabled ? 1 : 0.45
        }
        contentItem: Row {
            spacing: 8
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: big.text
                color: big.outline ? "#ff7477" : "white"
                font.bold: true
                font.pixelSize: 14
            }
            Rectangle {
                visible: big.keyHint.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: hintLabel.implicitWidth + 10
                height: hintLabel.implicitHeight + 2
                radius: 4
                color: Qt.rgba(1, 1, 1, 0.18)
                Label {
                    id: hintLabel
                    anchors.centerIn: parent
                    text: big.keyHint
                    color: "white"
                    font.pixelSize: 11
                }
            }
        }
    }

    contentItem: RowLayout {
        spacing: 18

    /* Review: the cards of this review */
    Rectangle {
        visible: root.queueMode
        Layout.preferredWidth: 200
        Layout.fillHeight: true
        radius: 10
        color: "#141417"

        ColumnLayout {
            anchors {
                fill: parent
                margins: 8
            }
            spacing: 4

            Label {
                Layout.leftMargin: 6
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                text: root.queueMode ? (root.queueCards.length === 1 ? qsTr("1 CARD TO REVIEW") :
                                        qsTr("%1 CARDS TO REVIEW").arg(root.queueCards.length)) : ""
                color: "#9a9a9f"
                font.pixelSize: 11
                font.letterSpacing: 1
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: root.queueMode ? root.queueCards : []
                currentIndex: root.queueIndex
                delegate: Rectangle {
                    id: queueRow
                    required property var modelData
                    required property int index
                    readonly property bool current: queueRow.index === root.queueIndex
                    width: ListView.view.width
                    height: 46
                    radius: 8
                    color: queueRow.current ? "#2a2a30" : (queueArea.containsMouse ? "#1f1f24" : "transparent")
                    Rectangle {
                        visible: queueRow.current
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 22
                        radius: 1.5
                        color: root.accent
                    }
                    Column {
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 12
                            rightMargin: 8
                        }
                        Label {
                            width: parent.width
                            text: queueRow.modelData.word
                            color: queueRow.current ? "white" : "#d6d6db"
                            font.pixelSize: 15
                            font.bold: queueRow.current
                            elide: Text.ElideRight
                        }
                        Label {
                            width: parent.width
                            text: queueRow.modelData.episode || ""
                            color: "#7d7d83"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: queueArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!queueRow.current) {
                                root.reviewSelect(queueRow.modelData.id);
                            }
                        }
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                Layout.margins: 6
                text: qsTr("↑ ↓ switch · Esc finish later")
                color: "#6e6e74"
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        /* The word, its reading, "New card" */
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Label {
                /* Full width when it fits; shrinks (and elides) only when
                 * the row is too narrow. fillWidth here split the space with
                 * the spacer and cut short words ("気持ち…"). */
                Layout.preferredWidth: implicitWidth
                Layout.minimumWidth: 0
                text: root.headword()
                color: "white"
                font.pixelSize: 26
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Label {
                Layout.alignment: Qt.AlignBaseline
                visible: root.term !== null && root.term.reading && root.term.reading !== root.term.expression
                text: root.term ? root.term.reading : ""
                color: "#9a9a9f"
                font.pixelSize: 15
            }
            Item { Layout.fillWidth: true }
            Label {
                text: root.queueMode ? qsTr("CARD %1 OF %2").arg(root.queueIndex + 1).arg(root.queueCards.length) :
                                       qsTr("NEW CARD")
                color: "#9a9a9f"
                font.pixelSize: 11
                font.letterSpacing: 1
            }
        }

        /* Lines: greyed ones are not on the card (+ Add), white ones are */
        Rectangle {
            Layout.fillWidth: true
            visible: !root.editing
            implicitHeight: linesColumn.implicitHeight + 12
            radius: 10
            color: "#141417"

            Column {
                id: linesColumn
                x: 6
                y: 6
                width: parent.width - 12

                Repeater {
                    model: root.shownRows
                    delegate: Rectangle {
                        id: lineRow
                        required property int modelData
                        readonly property bool inCard: modelData >= root.firstRow && modelData <= root.lastRow
                        readonly property bool locked: modelData >= root.origFirst && modelData <= root.origLast
                        readonly property bool removable: inCard && !locked &&
                            (modelData === root.firstRow || modelData === root.lastRow)
                        width: linesColumn.width
                        height: Math.max(34, lineLabel.implicitHeight + 10)
                        radius: 7
                        color: !inCard && lineHover.hovered ? "#1d1d21" : "transparent"

                        HoverHandler { id: lineHover }

                        Label {
                            id: lineLabel
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.right: lineAction.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            wrapMode: Text.Wrap
                            textFormat: Text.StyledText
                            text: root.lineMarkup(root.lineText(lineRow.modelData), lineRow.locked)
                            color: lineRow.inCard ? "white" : "#6f6f76"
                            font.pixelSize: 17
                        }

                        Item {
                            id: lineAction
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(actionButton.visible ? actionButton.implicitWidth : 0,
                                            lockLabel.visible ? lockLabel.implicitWidth : 0)
                            height: actionButton.implicitHeight

                            Label {
                                id: lockLabel
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: lineRow.locked && lineRow.modelData === root.origFirst
                                text: qsTr("hovered line")
                                color: "#6e6e74"
                                font.pixelSize: 11
                            }

                            Button {
                                id: actionButton
                                anchors.right: parent.right
                                visible: !lineRow.inCard || lineRow.removable
                                focusPolicy: Qt.NoFocus
                                leftPadding: 10
                                rightPadding: 10
                                topPadding: 3
                                bottomPadding: 3
                                text: lineRow.inCard ? qsTr("× Remove") : qsTr("+ Add")
                                onClicked: {
                                    if (!lineRow.inCard) {
                                        lineRow.modelData < root.firstRow ? root.addPreviousLine() : root.addNextLine();
                                    } else {
                                        lineRow.modelData === root.firstRow ? root.removeFirstLine() : root.removeLastLine();
                                    }
                                }
                                background: Rectangle {
                                    radius: height / 2
                                    color: lineRow.inCard ? Qt.rgba(0.898, 0.22, 0.231, actionButton.hovered ? 0.22 : 0.12) :
                                                            (actionButton.hovered ? "#323238" : "#26262b")
                                }
                                contentItem: Label {
                                    text: actionButton.text
                                    color: lineRow.inCard ? "#ff8a8c" : "#bdbdc2"
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }
        }

        /* Free editing of the sentence (replaces the line list) */
        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 110
            visible: root.editing

            TextArea {
                id: sentenceArea
                wrapMode: TextArea.Wrap
                selectByMouse: true
                color: "white"
                font.pixelSize: 16
                background: Rectangle {
                    radius: 10
                    color: "#141417"
                    border.color: sentenceArea.activeFocus ? root.accent : "transparent"
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                text: root.editing ? qsTr("Editing the text by hand: lines can't be added or removed now.") :
                                     qsTr("Grey lines aren't on the card. Adding a line also stretches the audio to cover it.")
                color: "#6e6e74"
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Label {
                text: root.editing ? qsTr("Back to lines") : qsTr("Edit text")
                color: textLinkHover.hovered ? "#dddddd" : "#9a9a9f"
                font.pixelSize: 12
                font.underline: true
                HoverHandler { id: textLinkHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (!root.editing) {
                            sentenceArea.text = root.joinedText();
                        }
                        root.editing = !root.editing;
                    }
                }
            }
        }

        /* Waveform */
        Item {
            id: waveform
            Layout.fillWidth: true
            Layout.preferredHeight: 96

            property string dragging: ""

            Rectangle {
                anchors.fill: parent
                radius: 10
                color: "#141417"
            }

            /* Lit background for the selected range */
            Rectangle {
                x: root.timeToX(root.selStart)
                width: Math.max(0, root.timeToX(root.selEnd) - x)
                height: parent.height
                color: Qt.rgba(0.898, 0.22, 0.231, 0.08)
            }

            Canvas {
                id: canvas
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const peaks = root.peaks;
                    if (!peaks || peaks.length === 0) {
                        return;
                    }
                    const barWidth = width / peaks.length;
                    const mid = height / 2;
                    for (let i = 0; i < peaks.length; ++i) {
                        const x = i * barWidth;
                        const inside = x + barWidth >= root.timeToX(root.selStart) &&
                                       x <= root.timeToX(root.selEnd);
                        ctx.fillStyle = inside ? "#f2f2f2" : "#4a4a52";
                        const h = Math.max(1, peaks[i] * (height - 12));
                        ctx.fillRect(x, mid - h / 2, Math.max(1, barWidth - 0.5), h);
                    }
                }
                Connections {
                    target: root
                    function onPeaksChanged() { canvas.requestPaint(); }
                    function onSelStartChanged() { canvas.requestPaint(); }
                    function onSelEndChanged() { canvas.requestPaint(); }
                }
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
            }

            /* Handles: a red line with small grips at both ends */
            Repeater {
                model: [
                    { time: root.selStart },
                    { time: root.selEnd }
                ]
                delegate: Item {
                    required property var modelData
                    x: root.timeToX(modelData.time) - 5
                    width: 10
                    height: waveform.height

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 2
                        height: parent.height
                        color: root.accent
                    }
                    Rectangle {
                        anchors.top: parent.top
                        width: parent.width
                        height: 10
                        radius: 2
                        color: root.accent
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 10
                        radius: 2
                        color: root.accent
                    }
                }
            }

            /* Moving playhead while audio plays */
            Rectangle {
                visible: root.playPos >= 0
                x: root.timeToX(root.playPos) - width / 2
                width: 2
                height: parent.height
                color: "white"
            }

            Label {
                anchors.centerIn: parent
                visible: root.loading || root.audioError.length > 0
                text: root.loading ? qsTr("Loading audio...") : root.audioError
                color: "#9a9a9f"
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.SizeHorCursor
                onPressed: function(mouse) {
                    const toStart = Math.abs(mouse.x - root.timeToX(root.selStart));
                    const toEnd = Math.abs(mouse.x - root.timeToX(root.selEnd));
                    waveform.dragging = toStart <= toEnd ? "start" : "end";
                    if (waveform.dragging === "start") {
                        root.setStart(root.xToTime(mouse.x));
                    } else {
                        root.setEnd(root.xToTime(mouse.x));
                    }
                }
                onPositionChanged: function(mouse) {
                    if (waveform.dragging === "start") {
                        root.setStart(root.xToTime(mouse.x));
                    } else if (waveform.dragging === "end") {
                        root.setEnd(root.xToTime(mouse.x));
                    }
                }
                onReleased: waveform.dragging = ""
            }
        }

        /* Play / reset on the left, nudges and length on the right */
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            PillButton {
                text: qsTr("▶ Play Selected Range")
                enabled: !root.loading && root.clipUrl.length > 0
                onClicked: root.playRange()
            }
            PillButton {
                text: qsTr("▶ Play Full Clip")
                enabled: !root.loading && root.clipUrl.length > 0
                onClicked: root.playFull()
            }
            PillButton {
                text: qsTr("Reset")
                onClicked: root.resetTrim(true)
            }

            Item { Layout.fillWidth: true }

            Label { text: qsTr("Start"); color: "#9a9a9f"; font.pixelSize: 12 }
            PillButton { text: "−"; onClicked: root.setStart(root.selStart - root.nudge) }
            PillButton { text: "+"; onClicked: root.setStart(root.selStart + root.nudge) }
            Label { Layout.leftMargin: 6; text: qsTr("End"); color: "#9a9a9f"; font.pixelSize: 12 }
            PillButton { text: "−"; onClicked: root.setEnd(root.selEnd - root.nudge) }
            PillButton { text: "+"; onClicked: root.setEnd(root.selEnd + root.nudge) }
            Label {
                Layout.leftMargin: 6
                color: "#dddddd"
                font.pixelSize: 12
                text: qsTr("%1 s").arg(Math.max(0, root.selEnd - root.selStart).toFixed(2))
            }
        }

        Label {
            Layout.fillWidth: true
            visible: root.deleteError.length > 0 || root.deleting
            text: root.deleting ? qsTr("Deleting…") : root.deleteError
            color: root.deleting ? "#9a9a9f" : "#ff8a8c"
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 6
            spacing: 10

            BigButton {
                Layout.fillWidth: true
                text: root.queueMode ? (root.queueCards.length > 1 ? qsTr("Add to Anki & next") : qsTr("Add to Anki")) :
                                       qsTr("Add to Anki")
                fill: root.addColor
                keyHint: root.editing ? "" : qsTr("Enter")
                enabled: !root.loading && !root.deleting
                onClicked: root.accept()
            }
            BigButton {
                text: root.queueMode ? qsTr("Delete card") :
                      root.cardExists ? qsTr("Delete card") : qsTr("Cancel")
                fill: root.cancelColor
                outline: !root.cardExists && !root.queueMode
                keyHint: root.editing ? "" : (root.queueMode ? qsTr("Del") : qsTr("Esc"))
                enabled: !root.deleting
                onClicked: root.queueMode ? root.reviewDelete() :
                           root.cardExists ? root.deleteCard() : root.reject()
            }
        }

        Label {
            Layout.alignment: Qt.AlignRight
            visible: root.cardExists || root.queueMode
            text: root.queueMode ? qsTr("Add it without sentence / audio / picture") :
                                   qsTr("Keep it without sentence / audio / picture")
            color: keepHover.hovered ? "#dddddd" : "#9a9a9f"
            font.pixelSize: 12
            font.underline: true
            HoverHandler { id: keepHover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    if (root.deleting) {
                        return;
                    }
                    if (root.queueMode) {
                        root.reviewBare();
                    } else {
                        root.reject();
                    }
                }
            }
        }
    }
    }
}
