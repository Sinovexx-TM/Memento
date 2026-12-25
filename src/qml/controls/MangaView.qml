import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Ripose.Memento

import "../util/Manga.js" as Manga
import "../util/Mal.js" as Mal

/* The manga half of the Library: series, volumes, continue reading, and
 * running mokuro on volumes that have no text yet. Covers the player.
 * Same look as the anime Library: tabs and icon buttons in the header, a
 * wide Continue reading card, a grid of volume covers on a series page.
 * Clicking a volume selects it and shows its numbers; the book button
 * reads it. */
Rectangle {
    id: root

    required property var player

    property var volumes: []
    property var series: []
    property var history: ({})
    property string currentKey: ""
    readonly property var current: root.series.find(s => s.key === root.currentKey) ?? null
    property string mokuroStatus: ""
    property bool mokuroInstalled: true
    /* Opened from the Library (or with no video): the arrow goes back there */
    readonly property bool hasFile: (root.player.state.path ?? "").length > 0

    /* Series page: the volume whose numbers are shown */
    property string selectedPath: ""
    readonly property var selected: root.current ?
        (root.current.volumes.find(v => v.path === root.selectedPath) ?? null) : null

    /* Known % per volume path (from the word highlighting helper) */
    property var coverage: ({})
    property var coverageBusy: ({})

    readonly property var undone: root.volumes.filter(v => !v.mokuro)
    readonly property var continueList: root.volumes
        .filter(v => {
            const h = root.history[v.path];
            return h && !h.done && (h.page ?? 0) > 0;
        })
        .sort((a, b) => (root.history[b.path].lastDate ?? 0) - (root.history[a.path].lastDate ?? 0))
        .slice(0, 8)

    readonly property color textColor: Theme.text
    readonly property color dimColor: Theme.text2
    readonly property color faintColor: Theme.text3
    readonly property color cardColor: Theme.surface
    readonly property color cardHover: Theme.raised
    readonly property color red: Theme.accent
    /* the mokuro note's "no text yet" state, hidden with × (this session) */
    property bool noticeDismissed: false

    visible: false

    /* The reader, for the controller */
    property alias reader: reader
    /* The light novel reader (a window of the Yomitan overlay) is open */
    readonly property bool bookOpen: bookReader.visible

    function bookKey(key) {
        bookReader.send(key);
    }

    /* From the book reader: its reading session (saved and logged like a
     * manga session) or a card with a picture of its page */
    function bookMessage(info) {
        if (info.book === "progress") {
            MangaLibrary.saveOpenSession(info.session);
        } else if (info.book === "finished") {
            if (MangaLibrary.finishSession(info.session)) {
                root.player.mangaToggl.ask(info.session);
            }
        } else if (info.book === "card") {
            AnkiClient.setMangaPage(info.image, [info.tag]);
            root.player.fillNoteNow(info.time, "", () => AnkiClient.setMangaPage("", []));
        }
    }
    color: Theme.bg

    Connections {
        target: root.player.mangaToggl
        function onSkipped(session) {
            if (!session.rated) {
                return;
            }
            if (session.book) {
                bookReader.unrate(session);
            } else {
                reader.unrate(session);
                root.history = MangaLibrary.history();
            }
        }
    }

    function open() {
        root.refresh();
        root.visible = true;
        root.forceActiveFocus();
        root.player.watchTracker.leave();
    }

    /* Back to the video (one of the Library's tabs: Player.leaveLibrary) */
    function close() {
        root.player.leaveLibrary();
    }

    function back() {
        if (root.currentKey.length > 0) {
            root.currentKey = "";
        } else {
            root.close();
        }
    }


    function refresh() {
        root.volumes = MangaLibrary.volumes();
        root.series = Manga.groupSeries(root.volumes);
        root.history = MangaLibrary.history();
    }

    function read(volume) {
        if (volume) {
            reader.open(volume);
        }
    }

    /* A series page, with `volume` (or the next one to read) selected */
    function showSeries(seriesKey, volume) {
        root.currentKey = seriesKey;
        const s = root.current;
        root.selectedPath = volume ? volume.path : (s ? (root.nextVolume(s) ?? s.volumes[0] ?? {}).path ?? "" : "");
        seriesFlick.contentY = 0;
    }

    /* The volume to read next: one in progress, else the first not finished */
    function nextVolume(series) {
        if (!series) {
            return null;
        }
        let best = null;
        for (const v of series.volumes) {
            const h = root.history[v.path];
            if (h && !h.done && (h.page ?? 0) > 0 &&
                (!best || (h.lastDate ?? 0) > (root.history[best.path].lastDate ?? 0))) {
                best = v;
            }
        }
        return best ?? series.volumes.find(v => !(root.history[v.path] ?? {}).done) ?? null;
    }

    /* UI refresh: romaji/English title from your MAL manga list ("" when
     * the series isn't on it; then the folder's Japanese title is used) */
    function enTitle(jaTitle) {
        const n = Mal.norm(jaTitle ?? "");
        if (n.length === 0) {
            return "";
        }
        const e = MalClient.cachedMangaList().find(x => Mal.titlesOf(x).some(t => Mal.norm(t) === n));
        return e && Mal.norm(e.title) !== n ? e.title : "";
    }

    function finishedCount(series) {
        return series ? series.volumes.filter(v => (root.history[v.path] ?? {}).done).length : 0;
    }

    /* "5,076 chars/hr" over all of a series' saved sessions, or "" */
    function seriesRate(series) {
        if (!series) {
            return "";
        }
        let chars = 0;
        let seconds = 0;
        for (const v of series.volumes) {
            const h = root.history[v.path];
            if (h) {
                chars += h.rateChars ?? 0;
                seconds += h.rateSeconds ?? 0;
            }
        }
        const r = Manga.rate(chars, seconds);
        return r.length > 0 ? qsTr("%1 chars/hr").arg(r) : "";
    }

    function progressText(volume) {
        const h = root.history[volume.path];
        if (!h) {
            return qsTr("Not started");
        }
        if (h.done) {
            return qsTr("Finished");
        }
        if ((h.page ?? 0) === 0) {
            return qsTr("Not started");
        }
        return qsTr("Page %1 / %2").arg((h.page ?? 0) + 1).arg(volume.pages);
    }

    function progressValue(volume) {
        const h = root.history[volume.path];
        if (!h) {
            return 0;
        }
        return h.done ? 1 : ((h.page ?? 0) > 0 ? ((h.page ?? 0) + 1) / Math.max(1, volume.pages) : 0);
    }

    /* Text of the white button on a series page */
    function readLabel(volume) {
        if (!volume) {
            return "";
        }
        const h = root.history[volume.path] ?? {};
        const label = Manga.volumeLabel(volume.name);
        if (h.done) {
            return qsTr("Read %1 again").arg(label);
        }
        return (h.page ?? 0) > 0 ? qsTr("Continue %1 · p. %2").arg(label).arg((h.page ?? 0) + 1) :
                                   qsTr("Read %1").arg(label);
    }

    function jobText(volume) {
        if (MangaLibrary.jobVolume === volume.path) {
            return MangaLibrary.jobTotal > 0 ?
                qsTr("mokuro %1 / %2").arg(MangaLibrary.jobDone).arg(MangaLibrary.jobTotal) :
                qsTr("mokuro starting…");
        }
        if (MangaLibrary.queue.indexOf(volume.path) >= 0) {
            return qsTr("Queued");
        }
        return "";
    }

    /* Every volume with text on the series page gets its known %: asked
     * one volume at a time (the selected one first), so the helper isn't
     * flooded; a failed answer stops the round (helper not running) */
    property var coverageQueue: []
    function queueCoverage(volumes) {
        root.coverageQueue = (volumes || []).filter(v =>
            v.mokuro.length > 0 && root.coverage[v.path] === undefined);
        root.coverageNext();
    }
    function coverageNext() {
        for (const path in root.coverageBusy) {
            if (root.coverageBusy[path]) {
                return;           /* the answer comes back here */
            }
        }
        while (root.coverageQueue.length > 0) {
            const volume = root.coverageQueue.shift();
            if (root.coverage[volume.path] === undefined && root.requestCoverage(volume)) {
                return;
            }
        }
    }

    /* Known % of a volume (needs its text): asks the highlighting helper
     * once per volume; nothing shown while there's no answer. Returns true
     * when a request went out. */
    function requestCoverage(volume) {
        if (!volume || volume.mokuro.length === 0 || root.coverage[volume.path] !== undefined ||
            root.coverageBusy[volume.path]) {
            return false;
        }
        const pages = MangaLibrary.loadVolume(volume.path);
        const lines = [];
        for (const page of pages) {
            for (const block of page.blocks || []) {
                const text = Manga.blockText(block);
                if (text.trim().length > 0) {
                    lines.push(text);
                }
            }
        }
        if (lines.length === 0) {
            return false;
        }
        const path = volume.path;
        root.coverageBusy[path] = true;
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            root.coverageBusy[path] = false;
            if (xhr.status !== 200) {
                root.coverageQueue = [];
                return;           /* helper not running: tried again next time */
            }
            try {
                const result = JSON.parse(xhr.responseText);
                if (result.pct !== null && result.pct !== undefined) {
                    const copy = Object.assign({}, root.coverage);
                    copy[path] = result.pct;
                    root.coverage = copy;
                }
            } catch (e) {
                /* no number then */
            }
            root.coverageNext();
        };
        xhr.open("POST", Features.helperUrl + "/coverage");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({ lines: lines }));
        return true;
    }

    function coverageColor(pct) {
        return pct >= 85 ? "#46d369" : pct >= 75 ? "#ef9f27" : "#e5383b";
    }

    onSelectedPathChanged: root.requestCoverage(root.selected)
    onCurrentChanged: {
        if (root.current) {
            const sel = root.selected;
            root.queueCoverage(sel ? [sel].concat(root.current.volumes.filter(v => v !== sel))
                                   : root.current.volumes);
        } else {
            root.coverageQueue = [];
        }
    }

    Connections {
        target: MangaLibrary
        /* The folder can be changed in Settings › Manga */
        function onRootChanged() {
            root.refresh();
        }
        function onVolumeFinished(path, success, error) {
            root.refresh();
            root.requestCoverage(root.selected);
        }
        function onInstallFinished(success, error) {
            root.mokuroStatus = success ? qsTr("mokuro installed.") : error;
            if (success) {
                root.mokuroInstalled = true;
            }
        }
        function onMokuroChecked(installed, detail) {
            root.mokuroInstalled = installed;
            root.mokuroStatus = installed ? detail : qsTr("mokuro isn't installed for this Python. %1").arg(detail);
        }
        function onHistoryChanged() {
            root.history = MangaLibrary.history();
        }
    }

    Keys.onEscapePressed: root.back()

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    /* Open book, white by default (the manga side's "read" icon) */
    component BookGlyph: Canvas {
        id: book
        property color fill: "white"
        onFillChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            const gap = w * 0.06;
            const mid = w / 2;
            ctx.reset();
            ctx.fillStyle = book.fill;
            /* Left page */
            ctx.beginPath();
            ctx.moveTo(mid - gap, h * 0.22);
            ctx.quadraticCurveTo(w * 0.3, h * 0.06, 0, h * 0.14);
            ctx.lineTo(0, h * 0.86);
            ctx.quadraticCurveTo(w * 0.3, h * 0.78, mid - gap, h * 0.96);
            ctx.closePath();
            ctx.fill();
            /* Right page */
            ctx.beginPath();
            ctx.moveTo(mid + gap, h * 0.22);
            ctx.quadraticCurveTo(w * 0.7, h * 0.06, w, h * 0.14);
            ctx.lineTo(w, h * 0.86);
            ctx.quadraticCurveTo(w * 0.7, h * 0.78, mid + gap, h * 0.96);
            ctx.closePath();
            ctx.fill();
        }
    }

    /* Round red read button with the book */
    component BookButton: Rectangle {
        id: bookButton
        property string tip: qsTr("Read")
        signal clicked()
        width: 46
        height: 46
        radius: width / 2
        color: bookArea.containsMouse ? "#ff1f2a" : root.red

        BookGlyph {
            anchors.centerIn: parent
            width: Math.round(bookButton.width * 0.46)
            height: Math.round(bookButton.width * 0.36)
        }
        MouseArea {
            id: bookArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: bookButton.clicked()
        }
        ToolTip.visible: bookArea.containsMouse && bookButton.tip.length > 0
        ToolTip.delay: 500
        ToolTip.text: bookButton.tip
    }

    /* White main button with the book (series page) */
    component ReadButton: Rectangle {
        id: readButton
        property string text: ""
        signal clicked()
        implicitWidth: readLabel.implicitWidth + 58
        implicitHeight: 42
        radius: 9
        color: readArea.containsMouse ? "#ffffff" : "#e6e6e6"

        BookGlyph {
            id: readGlyph
            fill: "#141414"
            anchors.verticalCenter: parent.verticalCenter
            x: 18
            width: 18
            height: 14
        }
        Text {
            id: readLabel
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: readGlyph.right
            anchors.leftMargin: 10
            text: readButton.text
            color: "#141414"
            font.pixelSize: 15
            font.bold: true
        }
        MouseArea {
            id: readArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: readButton.clicked()
        }
    }

    /* Square icon button with a tooltip (svg icon or a text glyph) */
    component HeaderIcon: Rectangle {
        id: hicon
        property string icon: ""
        property string glyph: ""
        property string tip: ""
        signal clicked()
        implicitWidth: 34
        implicitHeight: 34
        radius: 8
        color: hiconArea.containsMouse ? Theme.raised : "transparent"
        Image {
            visible: hicon.icon.length > 0
            anchors.centerIn: parent
            width: 18
            height: 18
            source: hicon.icon.length > 0 ? Utils.toImageProvider(hicon.icon, Qt.color("#dddddd")) : ""
            sourceSize.width: 36
            sourceSize.height: 36
        }
        Text {
            visible: hicon.glyph.length > 0
            anchors.centerIn: parent
            text: hicon.glyph
            color: "#dddddd"
            font.family: "Segoe UI Symbol"
            font.pixelSize: 17
        }
        MouseArea {
            id: hiconArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: hicon.clicked()
        }
        ToolTip.visible: hiconArea.containsMouse && hicon.tip.length > 0
        ToolTip.delay: 400
        ToolTip.text: hicon.tip
    }

    /* Small round label on a cover ("no text", "82% known"), dot in front */
    component CoverPill: Rectangle {
        id: pill
        property string text: ""
        property color dot: "#ef9f27"
        visible: pill.text.length > 0
        width: pillRow.implicitWidth + 14
        height: 18
        radius: 9
        color: "#d9000000"
        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 5
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: pill.dot
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.text
                color: "#f2f2f2"
                font.pixelSize: 11
            }
        }
    }

    /* Thin progress line along the bottom of a cover or picture */
    component CoverBar: Rectangle {
        id: coverBar
        property real value: 0
        visible: coverBar.value > 0
        height: 4
        color: "#66ffffff"
        Rectangle {
            width: parent.width * Math.min(1, coverBar.value)
            height: parent.height
            color: "#e5383b"
        }
    }

    /* "NN% known" with a coloured dot */
    component KnownLabel: Chip {
        property var pct: undefined
        visible: pct !== undefined
        dot: true
        tone: pct === undefined ? "neutral" : pct >= 85 ? "success" : pct >= 75 ? "warning" : "danger"
        text: pct !== undefined ? qsTr("%1% known").arg(pct) : ""
        tooltip: qsTr("Words in this volume you already know")
    }

    /* A series cover with its title (home grid) */
    component Cover: Item {
        id: cover
        property string source: ""
        property real progress: 0
        property string badge: ""
        property color badgeDot: "#ef9f27"
        property bool selected: false
        property bool next: false
        signal clicked()
        implicitWidth: 150
        implicitHeight: 225

        Rectangle {
            anchors.fill: parent
            color: "#262626"
            radius: 6
            clip: true

            Image {
                anchors.fill: parent
                source: cover.source
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 300
            }
            CoverBar {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                value: cover.progress
            }
            CoverPill {
                anchors {
                    left: parent.left
                    bottom: parent.bottom
                    margins: 7
                }
                text: cover.badge
                dot: cover.badgeDot
            }
        }
        /* Selected = white, next to read = red, hover = grey */
        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: 9
            color: "transparent"
            border.width: cover.selected || cover.next || coverArea.containsMouse ? 2 : 0
            border.color: cover.selected ? "white" : cover.next ? root.red : "#8a8a8a"
        }
        MouseArea {
            id: coverArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cover.clicked()
        }
    }

    /* Header */
    RowLayout {
        id: header
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: 40
            rightMargin: 40
            topMargin: 18
        }
        spacing: 12

        /* Series page: back to all series; home opened from a video: back to it */
        BackArrow {
            visible: root.currentKey.length > 0 || root.hasFile
            tip: root.currentKey.length > 0 ? qsTr("All series") : qsTr("Back to video")
            onClicked: root.back()
        }

        Text {
            text: qsTr("Library")
            color: root.textColor
            font.pixelSize: 26
            font.bold: true
        }

        LibraryTabs {
            Layout.leftMargin: 10
            player: root.player
            page: "manga"
            onHomeRequested: root.currentKey = ""
        }

        Item {
            Layout.fillWidth: true
        }

        OutlineButton {
            text: qsTr("Light novels")
            enabled: YomitanOverlay.active
            onClicked: bookReader.open()
        }

        HeaderIcon {
            icon: "lucide-folder"
            tip: qsTr("Manga folder…")
            onClicked: folderDialog.open()
        }

        HeaderIcon {
            icon: "lucide-refresh"
            tip: qsTr("Refresh")
            onClicked: root.refresh()
        }

        HeaderIcon {
            icon: "lucide-settings"
            tip: qsTr("Manga settings")
            onClicked: root.player.openOptions("manga")
        }
    }

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
            top: header.bottom
            bottom: parent.bottom
            leftMargin: 40
            rightMargin: 40
            topMargin: 12
            bottomMargin: 12
        }
        spacing: 12

        /* mokuro note: volumes without text, progress, errors. A quiet
         * strip; the button is outlined so it's never the loudest thing. */
        Rectangle {
            Layout.fillWidth: true
            visible: MangaLibrary.running || MangaLibrary.lastError.length > 0 ||
                     ((root.mokuroStatus.length > 0 || root.undone.length > 0) && !root.noticeDismissed)
            implicitHeight: jobColumn.implicitHeight + 14
            radius: Theme.radiusCard
            color: Theme.surface
            border.color: Theme.border

            ColumnLayout {
                id: jobColumn
                anchors {
                    fill: parent
                    leftMargin: 12
                    rightMargin: 10
                    topMargin: 7
                    bottomMargin: 7
                }
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle {
                        width: 7
                        height: 7
                        radius: 3.5
                        color: MangaLibrary.lastError.length > 0 ? Theme.danger :
                               MangaLibrary.running ? Theme.accent : Theme.warning
                    }
                    Text {
                        Layout.fillWidth: true
                        color: Theme.text2
                        font.family: Theme.font
                        font.pixelSize: Theme.caption
                        elide: Text.ElideRight
                        text: {
                            if (MangaLibrary.jobKind === "install") {
                                return qsTr("Installing mokuro (this downloads a few GB the first time)…");
                            }
                            if (MangaLibrary.running) {
                                const v = root.volumes.find(x => x.path === MangaLibrary.jobVolume);
                                const name = v ? Manga.seriesTitle(v.series) + " · " + Manga.volumeLabel(v.name) : MangaLibrary.jobVolume;
                                const left = MangaLibrary.queue.length;
                                return qsTr("Adding text with mokuro: %1").arg(name) +
                                    (MangaLibrary.jobTotal > 0 ? "  ·  " + MangaLibrary.jobDone + " / " + MangaLibrary.jobTotal : "") +
                                    (left > 0 ? "  ·  " + qsTr("%1 more queued").arg(left) : "");
                            }
                            if (MangaLibrary.lastError.length > 0) {
                                return MangaLibrary.lastError;
                            }
                            if (root.mokuroStatus.length > 0 && root.undone.length === 0) {
                                return root.mokuroStatus;
                            }
                            return root.undone.length === 1 ?
                                qsTr("1 volume has no text yet (needed to look words up)") :
                                qsTr("%1 volumes have no text yet (needed to look words up)").arg(root.undone.length);
                        }
                    }
                    OutlineButton {
                        visible: !MangaLibrary.running && root.undone.length > 0
                        text: qsTr("Run mokuro on all (%1)").arg(root.undone.length)
                        onClicked: runAllDialog.open()
                    }
                    OutlineButton {
                        visible: MangaLibrary.running
                        text: qsTr("Cancel")
                        onClicked: MangaLibrary.cancelMokuro()
                    }
                    OutlineButton {
                        visible: !MangaLibrary.running && (MangaLibrary.lastError.indexOf("install") >= 0 || !root.mokuroInstalled)
                        text: qsTr("Install mokuro")
                        onClicked: MangaLibrary.installMokuro()
                    }
                    IconButton {
                        visible: !MangaLibrary.running && MangaLibrary.lastError.length === 0
                        width: 28
                        height: 28
                        iconSize: 14
                        icon: "lucide-x"
                        tooltip: qsTr("Hide until next time")
                        onClicked: root.noticeDismissed = true
                    }
                }
                /* Progress of the running volume */
                Rectangle {
                    Layout.fillWidth: true
                    visible: MangaLibrary.running
                    height: 3
                    radius: 1.5
                    color: "#1affffff"
                    Rectangle {
                        height: parent.height
                        radius: 1.5
                        width: MangaLibrary.jobTotal > 0 ? parent.width * MangaLibrary.jobDone / MangaLibrary.jobTotal : parent.width * 0.15
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: Theme.normal } }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: MangaLibrary.running
                    text: MangaLibrary.jobLine
                    color: root.faintColor
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }

        Text {
            visible: MangaLibrary.root.length === 0 || root.volumes.length === 0
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: root.dimColor
            font.pixelSize: 15
            text: MangaLibrary.root.length === 0 ?
                qsTr("Choose your manga folder with the folder button (one folder per series; each volume is a folder of page images).") :
                qsTr("No volumes found in %1.").arg(MangaLibrary.root)
        }

        /* Home: continue reading + series grid */
        Flickable {
            id: homeFlick
            visible: root.currentKey.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: homeColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { }

            Column {
                id: homeColumn
                width: homeFlick.width - 12
                spacing: 14

                Text {
                    visible: root.continueList.length > 0
                    text: qsTr("Continue reading")
                    color: root.textColor
                    font.pixelSize: 18
                    font.bold: true
                }
                Flow {
                    visible: root.continueList.length > 0
                    width: parent.width
                    spacing: 18
                    Repeater {
                        model: root.continueList

                        /* UI refresh: cover on the left over its blurred art,
                         * chips, English + Japanese title, page / volumes,
                         * progress bar and a Keep reading button */
                        delegate: Rectangle {
                            id: card
                            required property var modelData
                            readonly property var seriesObj: root.series.find(x => x.key === card.modelData.seriesPath) ?? null
                            readonly property string ja: Manga.seriesTitle(card.modelData.series)
                            readonly property string en: root.enTitle(card.ja)
                            function padActivate() { root.read(card.modelData); }
                            signal clicked()
                            onClicked: root.showSeries(card.modelData.seriesPath, card.modelData)
                            Component.onCompleted: root.requestCoverage(card.modelData)

                            width: 470
                            height: 190
                            radius: Theme.radiusCard
                            clip: true
                            color: cardArea.containsMouse ? root.cardHover : root.cardColor
                            border.color: Theme.border
                            border.width: 1

                            MouseArea {
                                id: cardArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: card.clicked()
                            }

                            /* the cover's art, faint, behind everything */
                            Image {
                                anchors.fill: parent
                                source: card.modelData.cover
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 400
                                opacity: 0.12
                            }

                            Item {
                                id: cardCover
                                width: 126
                                height: parent.height
                                clip: true
                                Image {
                                    anchors.fill: parent
                                    source: card.modelData.cover
                                    fillMode: Image.PreserveAspectCrop
                                    verticalAlignment: Image.AlignTop
                                    asynchronous: true
                                    sourceSize.width: 260
                                }
                            }

                            ColumnLayout {
                                anchors {
                                    left: cardCover.right
                                    right: parent.right
                                    top: parent.top
                                    bottom: parent.bottom
                                    margins: Theme.s4
                                }
                                spacing: 4

                                Row {
                                    spacing: 6
                                    KnownLabel {
                                        pct: root.coverage[card.modelData.path]
                                    }
                                    Chip {
                                        readonly property string rate: root.seriesRate(card.seriesObj)
                                        visible: rate.length > 0
                                        text: rate
                                        tooltip: qsTr("Your reading speed in this series (characters per hour)")
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    text: card.en.length > 0 ? card.en : card.ja
                                    color: root.textColor
                                    font.family: Theme.font
                                    font.pixelSize: 18
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: (card.en.length > 0 ? card.ja + "  ·  " : "") + Manga.volumeLabel(card.modelData.name)
                                    color: root.dimColor
                                    font.family: Theme.font
                                    font.pixelSize: Theme.caption
                                    elide: Text.ElideRight
                                }
                                Item { Layout.fillHeight: true }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.progressText(card.modelData)
                                        color: root.dimColor
                                        font.family: Theme.font
                                        font.pixelSize: Theme.caption
                                    }
                                    Text {
                                        text: card.seriesObj ?
                                                  qsTr("%1 of %2 volumes finished").arg(root.finishedCount(card.seriesObj)).arg(card.seriesObj.volumes.length) : ""
                                        color: root.faintColor
                                        font.family: Theme.font
                                        font.pixelSize: Theme.caption
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 3
                                    radius: 1.5
                                    color: "#1affffff"
                                    Rectangle {
                                        height: parent.height
                                        radius: parent.radius
                                        width: parent.width * Math.max(0, Math.min(1, root.progressValue(card.modelData)))
                                        color: Theme.accent
                                    }
                                }
                                PageButton {
                                    Layout.topMargin: 6
                                    active: true
                                    text: "📖  " + qsTr("Keep reading")
                                    onClicked: root.read(card.modelData)
                                }
                            }
                        }
                    }
                }

                Row {
                    visible: root.series.length > 0
                    spacing: 8
                    Text {
                        text: qsTr("All series")
                        color: root.textColor
                        font.family: Theme.font
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                    Text {
                        anchors.baseline: parent.children[0].baseline
                        text: root.series.length === 1 ? qsTr("1 series") : qsTr("%1 series").arg(root.series.length)
                        color: root.faintColor
                        font.family: Theme.font
                        font.pixelSize: Theme.caption
                    }
                }
                Flow {
                    width: parent.width
                    spacing: 18
                    Repeater {
                        model: root.series
                        delegate: Column {
                            required property var modelData
                            spacing: 4
                            Cover {
                                source: modelData.cover
                                progress: root.finishedCount(modelData) / Math.max(1, modelData.volumes.length)
                                badge: {
                                    const missing = modelData.volumes.filter(v => v.mokuro.length === 0).length;
                                    if (missing === 0) {
                                        return "";
                                    }
                                    return missing === modelData.volumes.length ? qsTr("no text") :
                                                                                  qsTr("%1 no text").arg(missing);
                                }
                                onClicked: root.showSeries(modelData.key, null)
                            }
                            Text {
                                readonly property string en: root.enTitle(modelData.title)
                                width: 150
                                text: en.length > 0 ? en : modelData.title
                                color: root.textColor
                                font.family: Theme.font
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Text {
                                width: 150
                                elide: Text.ElideRight
                                text: (root.enTitle(modelData.title).length > 0 ? modelData.title + "  ·  " : "") +
                                      (modelData.volumes.length === 1 ? qsTr("1 vol") :
                                       qsTr("%1 vols").arg(modelData.volumes.length))
                                color: root.dimColor
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }
        }

        /* Series page: the series, its volumes as covers, the selected
         * volume's numbers on the right */
        RowLayout {
            visible: root.currentKey.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 24

            Flickable {
                id: seriesFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentHeight: seriesColumn.implicitHeight + 10
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { }

                Column {
                    id: seriesColumn
                    width: seriesFlick.width - 12
                    spacing: 18

                    Row {
                        spacing: 20
                        Rectangle {
                            width: 120
                            height: 180
                            radius: 6
                            color: "#262626"
                            clip: true
                            Image {
                                anchors.fill: parent
                                source: root.current ? root.current.cover : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 240
                            }
                        }
                        Column {
                            anchors.bottom: parent.bottom
                            spacing: 10
                            width: seriesColumn.width - 140
                            Text {
                                width: parent.width
                                text: root.current ? root.current.title : ""
                                color: root.textColor
                                font.pixelSize: 28
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Flow {
                                width: parent.width
                                spacing: 6
                                Repeater {
                                    model: {
                                        const s = root.current;
                                        if (!s) {
                                            return [];
                                        }
                                        const chips = [s.volumes.length === 1 ? qsTr("1 volume") : qsTr("%1 volumes").arg(s.volumes.length)];
                                        const done = root.finishedCount(s);
                                        if (done > 0) {
                                            chips.push(qsTr("%1 finished").arg(done));
                                        }
                                        const r = root.seriesRate(s);
                                        if (r.length > 0) {
                                            chips.push(r);
                                        }
                                        const missing = s.volumes.filter(v => v.mokuro.length === 0).length;
                                        if (missing > 0) {
                                            chips.push(qsTr("%1 without text").arg(missing));
                                        }
                                        return chips;
                                    }
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: chipText.implicitWidth + 18
                                        height: 24
                                        radius: 12
                                        color: "#242428"
                                        Text {
                                            id: chipText
                                            anchors.centerIn: parent
                                            text: modelData
                                            color: "#bbbbbb"
                                            font.pixelSize: 12
                                        }
                                    }
                                }
                            }
                            ReadButton {
                                readonly property var target: root.nextVolume(root.current) ?? (root.current ? root.current.volumes[0] : null)
                                visible: target !== null && target !== undefined
                                text: root.readLabel(target)
                                onClicked: root.read(target)
                            }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 16
                        Repeater {
                            model: root.current ? root.current.volumes : []
                            delegate: Column {
                                id: volumeTile
                                required property var modelData
                                spacing: 5
                                Cover {
                                    implicitWidth: 120
                                    implicitHeight: 180
                                    source: volumeTile.modelData.cover
                                    progress: root.progressValue(volumeTile.modelData)
                                    readonly property var known: root.coverage[volumeTile.modelData.path]
                                    badge: volumeTile.modelData.mokuro.length === 0 ? qsTr("no text") :
                                           known !== undefined ? qsTr("%1% known").arg(known) : ""
                                    badgeDot: known !== undefined ? root.coverageColor(known) : "#ef9f27"
                                    selected: root.selectedPath === volumeTile.modelData.path
                                    next: (root.nextVolume(root.current) ?? {}).path === volumeTile.modelData.path
                                    onClicked: root.selectedPath = volumeTile.modelData.path

                                    /* Finished: green tick */
                                    Rectangle {
                                        visible: (root.history[volumeTile.modelData.path] ?? {}).done === true
                                        anchors {
                                            top: parent.top
                                            right: parent.right
                                            margins: 6
                                        }
                                        width: 20
                                        height: 20
                                        radius: 10
                                        color: "#46d369"
                                        Text {
                                            anchors.centerIn: parent
                                            text: "✓"
                                            color: "#0b0b0b"
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                    }
                                }
                                Text {
                                    width: 120
                                    text: Manga.volumeLabel(volumeTile.modelData.name)
                                    color: root.textColor
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: 120
                                    text: {
                                        const job = root.jobText(volumeTile.modelData);
                                        return job.length > 0 ? job : root.progressText(volumeTile.modelData);
                                    }
                                    color: root.dimColor
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            /* The selected volume */
            Rectangle {
                id: panel
                visible: root.selected !== null
                Layout.preferredWidth: 300
                Layout.alignment: Qt.AlignTop
                implicitHeight: panelColumn.implicitHeight + 36
                radius: 12
                color: "#1c1c20"
                border.color: "#2a2a2f"

                Column {
                    id: panelColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 18
                    }
                    spacing: 14

                    Row {
                        spacing: 14
                        Rectangle {
                            width: 76
                            height: 114
                            radius: 5
                            color: "#262626"
                            clip: true
                            Image {
                                anchors.fill: parent
                                source: root.selected ? root.selected.cover : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 160
                            }
                        }
                        Column {
                            width: panelColumn.width - 90
                            spacing: 4
                            Text {
                                width: parent.width
                                text: root.selected ? Manga.volumeLabel(root.selected.name) : ""
                                color: root.textColor
                                font.pixelSize: 20
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: root.selected ? root.selected.name : ""
                                color: root.faintColor
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                            }
                            Text {
                                width: parent.width
                                text: root.selected ? qsTr("%1 pages").arg(root.selected.pages) : ""
                                color: root.dimColor
                                font.pixelSize: 12
                            }
                        }
                    }

                    /* Numbers: label on the left, value on the right */
                    Column {
                        width: parent.width
                        spacing: 0
                        Repeater {
                            model: {
                                const v = root.selected;
                                if (!v) {
                                    return [];
                                }
                                const h = root.history[v.path] ?? {};
                                const rows = [[qsTr("Progress"), root.progressText(v)]];
                                if ((h.rateChars ?? 0) > 0) {
                                    rows.push([qsTr("Characters read"), h.rateChars.toLocaleString()]);
                                }
                                if ((h.rateSeconds ?? 0) > 0) {
                                    rows.push([qsTr("Time"), Manga.formatMinutes(h.rateSeconds)]);
                                }
                                const r = Manga.rate(h.rateChars ?? 0, h.rateSeconds ?? 0);
                                if (r.length > 0) {
                                    rows.push([qsTr("Speed"), qsTr("%1 chars/hr").arg(r)]);
                                }
                                const job = root.jobText(v);
                                rows.push([qsTr("Text"), job.length > 0 ? job : (v.mokuro.length > 0 ? qsTr("✓ ready") : qsTr("none yet"))]);
                                return rows;
                            }
                            delegate: Item {
                                required property var modelData
                                width: panelColumn.width
                                height: 30
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData[0]
                                    color: root.dimColor
                                    font.pixelSize: 13
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    text: modelData[1]
                                    color: root.textColor
                                    font.pixelSize: 13
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: 1
                                    color: "#26262b"
                                }
                            }
                        }
                        Item {
                            visible: root.selected !== null && root.selected.mokuro.length > 0
                            width: panelColumn.width
                            height: 30
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("Known")
                                color: root.dimColor
                                font.pixelSize: 13
                            }
                            KnownLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                pct: root.selected ? root.coverage[root.selected.path] : undefined
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                visible: root.selected !== null && root.coverage[root.selected.path] === undefined
                                text: "—"
                                color: root.faintColor
                                font.pixelSize: 13
                            }
                        }
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 10
                        ReadButton {
                            Layout.fillWidth: true
                            text: {
                                const h = root.selected ? (root.history[root.selected.path] ?? {}) : {};
                                return h.done ? qsTr("Read again") : (h.page ?? 0) > 0 ? qsTr("Continue") : qsTr("Read");
                            }
                            onClicked: root.read(root.selected)
                        }
                        OutlineButton {
                            visible: root.selected !== null && root.selected.mokuro.length === 0
                            enabled: root.selected !== null && root.jobText(root.selected).length === 0
                            text: qsTr("Run mokuro")
                            onClicked: MangaLibrary.runMokuro([root.selected.path])
                        }
                    }
                }
            }
        }
    }

    /* Outlined small button (mokuro actions) */
    component OutlineButton: Rectangle {
        id: outline
        property string text: ""
        signal clicked()
        implicitWidth: outlineLabel.implicitWidth + 22
        implicitHeight: 28
        radius: 7
        color: outlineArea.containsMouse ? "#2a2a30" : "transparent"
        border.color: "#4a4a50"
        opacity: enabled ? 1 : 0.4
        Text {
            id: outlineLabel
            anchors.centerIn: parent
            text: outline.text
            color: "#eeeeee"
            font.pixelSize: 12
        }
        MouseArea {
            id: outlineArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: outline.clicked()
        }
    }

    MangaReader {
        id: reader
        anchors.fill: parent
        player: root.player
        onClosed: finished => {
            root.refresh();
            root.forceActiveFocus();
            if (finished) {
                root.player.mangaToggl.ask(finished);
            }
        }
    }

    /* Light novels: the overlay shows its reader window over Memento. Memento
     * keeps the keyboard, so this item passes the keys on. */
    Rectangle {
        id: bookReader

        property int count: 0

        anchors.fill: parent
        visible: false
        color: "#141416"
        focus: visible

        function send(key) {
            YomitanOverlay.setText([{ open: true, root: MangaLibrary.root, key: key, n: ++count }], "reader");
        }

        /* Skipped session: the overlay keeps the books' reading speed */
        function unrate(session) {
            YomitanOverlay.setText([{ unrate: { path: session.path, chars: session.chars, seconds: session.seconds },
                                      n: ++count }], "reader");
        }

        function open() {
            visible = true;
            forceActiveFocus();
            send("");
        }

        function close() {
            visible = false;
            root.forceActiveFocus();
        }

        Keys.onPressed: event => {
            const names = {
                [Qt.Key_Left]: "left", [Qt.Key_Right]: "right",
                [Qt.Key_Down]: "next", [Qt.Key_PageDown]: "next", [Qt.Key_Space]: "next",
                [Qt.Key_Up]: "prev", [Qt.Key_PageUp]: "prev",
                [Qt.Key_Escape]: "back", [Qt.Key_Backspace]: "back",
                [Qt.Key_Return]: "select", [Qt.Key_Enter]: "select",
                [Qt.Key_Plus]: "bigger", [Qt.Key_Equal]: "bigger", [Qt.Key_Minus]: "smaller"
            };
            if (names[event.key]) {
                send(names[event.key]);
                event.accepted = true;
            }
        }

        Connections {
            target: root.player.mangaToggl
            function onVisibleChanged() {
                if (bookReader.visible && !root.player.mangaToggl.visible) {
                    bookReader.forceActiveFocus();
                }
            }
        }

        /* Nothing underneath reacts to the mouse */
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onWheel: wheel => wheel.accepted = true
        }

        Connections {
            target: YomitanOverlay
            function onPopupOpenChanged() {
                if (bookReader.visible && !YomitanOverlay.popupOpen) {
                    bookReader.close();
                }
            }
            function onActiveChanged() {
                if (bookReader.visible && !YomitanOverlay.active) {
                    bookReader.close();
                }
            }
        }
    }

    FolderDialog {
        id: folderDialog
        title: qsTr("Manga folder (one folder per series)")
        currentFolder: MangaLibrary.root.length > 0 ? "file:///" + MangaLibrary.root : ""
        onAccepted: {
            MangaLibrary.root = MangaLibrary.localPath(folderDialog.selectedFolder);
            root.refresh();
        }
    }

    /* Same dialog look as the card builder */
    component DarkDialog: Dialog {
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        padding: 22
        topPadding: 20
        leftInset: 0
        topInset: 0
        rightInset: 0
        bottomInset: 0
        header: null
        footer: null
        background: Rectangle {
            color: "#1b1b1f"
            radius: 14
            border.color: "#14ffffff"
        }
        Overlay.modal: Rectangle {
            color: "#99000000"
        }
    }

    /* "Run on all" can mean hours of work: ask first */
    DarkDialog {
        id: runAllDialog
        width: Math.min(parent.width - 40, 480)

        ColumnLayout {
            anchors.fill: parent
            spacing: 12
            Label {
                text: root.undone.length === 1 ? qsTr("Run mokuro on 1 volume?") :
                                                 qsTr("Run mokuro on %1 volumes?").arg(root.undone.length)
                color: "white"
                font.pixelSize: 18
                font.bold: true
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Label.WordWrap
                color: "#cfcfcf"
                text: {
                    const counts = {};
                    for (const v of root.undone) {
                        const t = Manga.seriesTitle(v.series);
                        counts[t] = (counts[t] ?? 0) + 1;
                    }
                    return Object.keys(counts).map(t => "• " + t + " (" + counts[t] + ")").join("\n");
                }
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Label.WordWrap
                color: "#8a8a90"
                text: qsTr("This can take hours and keeps the graphics card busy. You can cancel at any time; finished volumes keep their text.")
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 10
                OutlineButton {
                    text: qsTr("Cancel")
                    implicitHeight: 34
                    onClicked: runAllDialog.close()
                }
                PageButton {
                    text: qsTr("Run mokuro")
                    active: true
                    radius: 9
                    implicitHeight: 34
                    onClicked: {
                        runAllDialog.close();
                        MangaLibrary.runMokuro(root.undone.map(v => v.path));
                    }
                }
            }
        }
    }

}
