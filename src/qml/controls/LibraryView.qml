import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import Ripose.Memento

import "../util/Library.js" as Library
import "../util/Mal.js" as Mal

/* Anime library: series in the library folder with AniList posters, clean
 * episode names, what's watched, and "Continue watching" (logic in
 * util/Library.js, history in WatchHistory). Covers the player while open. */
Rectangle {
    id: root

    required property var player

    readonly property color textColor: Theme.text
    readonly property color dimColor: Theme.text2
    readonly property color faintColor: Theme.text3
    readonly property color cardColor: Theme.surface
    readonly property color cardHover: Theme.raised
    readonly property color accent: Theme.accent
    readonly property color doneColor: Theme.success

    readonly property bool hasFile: (root.player.state.path ?? "").length > 0

    /* Sizes follow the window: designed at 1280 px wide */
    readonly property real scale: Math.min(1.5, Math.max(0.8, root.width / 1280))
    readonly property real margin: 40
    readonly property real posterWidth: Math.round(175 * root.scale)

    property var seriesList: []
    property var continueItems: []
    /* Series page shown; null = home */
    property var current: null
    property string currentKey: ""
    property bool dirty: true

    /* Files of the playlist the Library started; while one of them plays,
     * mpv's autoload script is off so other shows are not queued */
    property var playlistKeys: ({})

    /* Series keys waiting for an automatic AniList lookup */
    property var posterQueue: []
    property string posterBusy: ""
    property var posterTried: ({})

    visible: false
    color: Theme.bg

    function open() {
        root.currentKey = "";
        root.current = null;
        root.padItem = null;
        homeFlick.contentY = 0;
        /* Saves the position first, so the list below shows it */
        root.player.watchTracker.leave();
        root.refresh();
        root.visible = true;
        root.forceActiveFocus();
    }

    function close() {
        root.visible = false;
        root.player.forceActiveFocus();
    }

    function refresh() {
        const history = WatchHistory.entries();
        const names = WatchHistory.names();
        const media = WatchHistory.media();
        const list = [];
        for (const folder of WatchHistory.seriesFolders()) {
            const s = Library.buildSeries(folder, WatchHistory.videosIn(folder.path), history, names, media);
            if (s.sections.length > 0) {
                list.push(s);
            }
        }
        /* Videos lying directly in the library folder, grouped by show */
        for (const group of Library.groupLoose(WatchHistory.libraryRoot, WatchHistory.looseVideos())) {
            list.push(Library.buildSeries(group.folder, group.files, history, names, media));
        }
        list.sort((a, b) => a.title.localeCompare(b.title, undefined, { sensitivity: "base" }));
        root.seriesList = list;
        root.continueItems = Library.continueList(list);
        root.current = root.currentKey.length > 0 ?
            (list.find(s => s.key === root.currentKey) ?? null) : null;
        if (root.current === null) {
            root.currentKey = "";
        }
        root.dirty = false;
        root.queuePosters();
    }

    /* Look up posters for series that have none yet (once per session) */
    function queuePosters() {
        const queue = root.posterQueue.slice();
        for (const s of root.seriesList) {
            if (!s.media && !root.posterTried[s.key] && queue.indexOf(s.key) < 0 && s.key !== root.posterBusy) {
                queue.push(s.key);
            }
        }
        root.posterQueue = queue;
        root.nextPoster();
    }

    function nextPoster() {
        if (root.posterBusy.length > 0 || root.posterQueue.length === 0) {
            return;
        }
        const key = root.posterQueue[0];
        root.posterQueue = root.posterQueue.slice(1);
        const series = root.seriesList.find(s => s.key === key);
        if (!series) {
            root.nextPoster();
            return;
        }
        const tried = root.posterTried;
        tried[key] = true;
        root.posterTried = tried;
        root.posterBusy = key;
        WatchHistory.searchAniList(series.guess, "auto:" + key);
    }

    /* Settings > Behavior > File names */
    property bool showFolderName: true

    function showSeries(series) {
        root.showFolderName = String(WatchHistory.option("series-folder-name", true)) === "true";
        root.currentKey = series ? series.key : "";
        root.current = series;
        root.padItem = null;
        seriesFlick.contentY = 0;
    }

    /* Plays an episode and queues the rest of its show (main episodes after
     * it; an extra plays alone). Nothing from other folders is added. */
    function play(episode, fromStart) {
        const series = root.current && root.current.sections.some(
            s => s.episodes.some(e => e.key === episode.key)) ? root.current :
            root.seriesList.find(s => s.sections.some(sec => sec.episodes.some(e => e.key === episode.key)));
        const following = series && !episode.extra ?
            series.main.filter(e => e.index > episode.index && !e.ghost).map(e => e.path) : [];

        const keys = {};
        keys[Library.key(episode.path)] = true;
        following.forEach(p => keys[Library.key(p)] = true);
        root.playlistKeys = keys;
        root.setAutoload(false);

        const resume = !fromStart && (!episode.done || episode.rewatch) && episode.progress > 0 &&
            (episode.dur <= 0 || episode.pos < episode.dur - 10);
        const options = resume ? [`start=${Math.max(0, Math.floor(episode.pos - 3))}`] : [];
        root.player.controller.loadFile(episode.path, false, options);
        for (const path of following) {
            root.player.controller.loadFile(path, true);
        }
        root.close();
    }

    /* UI refresh: the Library series a MyAnimeList entry is matched to
     * (mal_matches.json show name = series title or search name), or null */
    function seriesForMal(malId) {
        if (root.seriesList.length === 0) {
            root.refresh();
        }
        const matches = MalClient.matches();
        const shows = Object.keys(matches).filter(k => matches[k].id === malId)
            .map(k => k.split("|")[0]);
        if (shows.length === 0) {
            return null;
        }
        return root.seriesList.find(s => shows.indexOf(Mal.norm(s.title)) >= 0 ||
                                         shows.indexOf(Mal.norm(s.guess)) >= 0) ?? null;
    }

    /* UI refresh: the MAL list entry matched to a local series, or null */
    property var malCache: []
    function malFor(series) {
        if (!series) {
            return null;
        }
        if (root.malCache.length === 0) {
            root.malCache = MalClient.cachedList();
        }
        const matches = MalClient.matches();
        const names = [Mal.norm(series.title), Mal.norm(series.guess ?? "")];
        for (const k of Object.keys(matches)) {
            if (names.indexOf(k.split("|")[0]) >= 0) {
                const id = matches[k].id;
                return root.malCache.find(e => e.id === id) ?? null;
            }
        }
        return null;
    }

    /* "Ep 10" from an episode's short label ("E10") */
    function epName(e) {
        return /^E\d/.test(e.short) ? qsTr("Ep %1").arg(e.short.slice(1)) : e.short;
    }

    /* Plays the next episode (or the first) of a MAL entry's local series;
     * false when it has no files here */
    function playMal(malId) {
        const series = root.seriesForMal(malId);
        if (!series || series.main.length === 0) {
            return false;
        }
        root.play(series.next ?? series.main.find(e => !e.ghost) ?? series.main[0], false);
        return true;
    }

    /* mpv's autoload.lua (if installed) queues the whole folder, other shows
     * included; off while the Library's playlist plays */
    function setAutoload(on) {
        root.player.controller.command(["change-list", "script-opts", "append",
                                        on ? "autoload-disabled=no" : "autoload-disabled=yes"]);
    }

    function statusText(series) {
        if (series.total === 0) {
            return qsTr("Extras only");
        }
        if (series.finished) {
            return qsTr("✓ Finished · %1 of %2").arg(series.watched).arg(series.total);
        }
        if (!series.started) {
            return qsTr("Not started");
        }
        /* "Ep 10 of 131": the episode you're on, out of MAL's count (the
         * folder may only hold some of the files) */
        const mal = root.malFor(series);
        /* on MAL with no episode count yet (still airing): "?" */
        const total = mal ? (mal.episodes > 0 ? mal.episodes : "?") : series.total;
        return series.next ? qsTr("%1 of %2").arg(root.epName(series.next)).arg(total) :
                             qsTr("%1 of %2").arg(series.watched).arg(total);
    }

    function nextText(series) {
        const e = series.next;
        if (!e) {
            return "";
        }
        if (series.resume) {
            return e.dur > 0 ? qsTr("%1 · %2 left").arg(root.epName(e)).arg(Library.formatTime(Math.max(0, e.dur - e.pos))) :
                               qsTr("%1 · resume at %2").arg(root.epName(e)).arg(Library.formatTime(e.pos));
        }
        return qsTr("%1 · up next").arg(root.epName(e));
    }

    Connections {
        target: WatchHistory
        function onChanged() {
            if (root.visible) {
                root.refresh();
            } else {
                root.dirty = true;
            }
        }
        function onLibraryRootChanged() {
            root.currentKey = "";
            root.refresh();
        }
        function onAniListResults(tag, success, results, error) {
            if (!tag.startsWith("auto:")) {
                return;
            }
            const key = tag.substring(5);
            root.posterBusy = "";
            if (success) {
                /* First result; nothing found = fallback tile */
                const series = root.seriesList.find(s => s.key === key);
                WatchHistory.setMedia(key, results.length > 0 ? results[0] :
                                      { none: true, guess: series ? series.guess : "" });
            }
            root.nextPoster();
        }
    }

    /* A file opened some other way (drag and drop, Recent) */
    Connections {
        target: root.player.state
        function onPathChanged() {
            const path = root.player.state.path ?? "";
            if (path.length > 0 && Object.keys(root.playlistKeys).length > 0 &&
                    !root.playlistKeys[Library.key(path)]) {
                /* Left the Library's playlist: autoload back on */
                root.playlistKeys = ({});
                root.setAutoload(true);
            }
            if (root.visible && root.hasFile) {
                root.close();
            }
        }
    }

    /* Controller: the selected card / poster / episode (null = none yet) */
    property var padItem: null

    /* Items the D-pad moves through on the page shown, in reading order */
    function padList() {
        const out = [];
        if (root.current === null) {
            out.push(waitingBanner);
            for (let i = 0; i < continueRepeater.count; ++i)
                out.push(continueRepeater.itemAt(i));
            for (let i = 0; i < tileRepeater.count; ++i)
                out.push(tileRepeater.itemAt(i));
        } else {
            for (let s = 0; s < sectionRepeater.count; ++s) {
                const section = sectionRepeater.itemAt(s);
                if (!section || !section.visible)
                    continue;
                for (let j = 0; j < section.rows.count; ++j)
                    out.push(section.rows.itemAt(j));
            }
        }
        return out.filter(item => item && item.visible);
    }

    function padScroll() {
        const item = root.padItem;
        const flick = root.current === null ? homeFlick : seriesFlick;
        if (!item)
            return;
        const p = item.mapToItem(flick.contentItem, 0, 0);
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        if (p.y < flick.contentY + 10)
            flick.contentY = Math.max(0, p.y - 40);
        else if (p.y + item.height > flick.contentY + flick.height - 10)
            flick.contentY = Math.min(maxY, p.y + item.height - flick.height + 40);
    }

    /* D-pad moves the selection, A opens / plays it, B goes back */
    function handleGamepad(name) {
        if (name === "b") {
            root.padItem = null;
            if (root.current !== null)
                root.showSeries(null);
            else if (root.hasFile)
                root.close();
            return;
        }
        const list = root.padList();
        if (list.length === 0)
            return;
        const cur = list.indexOf(root.padItem);
        if (cur < 0) {
            /* First press selects: the next episode on a series page */
            const next = list.find(item => item.isNext === true);
            root.padItem = next ?? list[0];
            root.padScroll();
            return;
        }
        if (name === "a") {
            root.padItem.padActivate();
            return;
        }
        let target = cur;
        if (name === "left") {
            target = Math.max(0, cur - 1);
        } else if (name === "right") {
            target = Math.min(list.length - 1, cur + 1);
        } else if (name === "up" || name === "down") {
            /* Nearest row above / below, then the closest item in it */
            const centre = item => item.mapToItem(root, item.width / 2, item.height / 2);
            const c = centre(list[cur]);
            const down = name === "down";
            const others = list.map((item, i) => ({ i: i, p: centre(item) }))
                .filter(o => down ? o.p.y > c.y + 5 : o.p.y < c.y - 5);
            if (others.length === 0)
                return;
            const rowY = others.reduce((best, o) =>
                Math.abs(o.p.y - c.y) < Math.abs(best - c.y) ? o.p.y : best, others[0].p.y);
            const row = others.filter(o => Math.abs(o.p.y - rowY) < 5);
            target = row.reduce((best, o) =>
                Math.abs(o.p.x - c.x) < Math.abs(best.p.x - c.x) ? o : best, row[0]).i;
        } else {
            return;
        }
        root.padItem = list[target];
        root.padScroll();
    }

    Keys.onEscapePressed: {
        if (root.current !== null) {
            root.showSeries(null);
        } else {
            root.player.leaveLibrary();
        }
    }

    /* Keep the mouse (and the cursor) away from the player underneath */
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        cursorShape: Qt.ArrowCursor
        onWheel: wheel => wheel.accepted = true
    }

    /* Inline components cannot see ids of this file: colours are literal */


    /* Thin progress bar */
    component Bar: Rectangle {
        property real value: 0
        property color fill: "#e5383b"
        implicitHeight: 4
        radius: 2
        color: "#3d3d3d"
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, parent.value))
            height: parent.height
            radius: parent.radius
            color: parent.fill
        }
    }

    /* Play triangle with rounded corners (the ▶ character is too sharp) */
    component PlayGlyph: Canvas {
        id: glyph
        property color fill: "white"
        onFillChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const r = Math.min(width, height) * 0.16;
            ctx.reset();
            ctx.fillStyle = glyph.fill;
            ctx.strokeStyle = glyph.fill;
            ctx.lineJoin = "round";
            ctx.lineWidth = 2 * r;
            ctx.beginPath();
            ctx.moveTo(r, r);
            ctx.lineTo(width - r, height / 2);
            ctx.lineTo(r, height - r);
            ctx.closePath();
            ctx.fill();
            ctx.stroke();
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

    /* Poster, or a coloured tile with the title when there is none */
    component Poster: Rectangle {
        id: poster

        property var series: null
        property bool showTitle: true

        color: series && series.poster.length > 0 && image.status === Image.Ready ?
                   "#262a33" : Qt.hsla(Library.tileHue(series ? series.title : ""), 0.45, 0.28, 1)
        radius: 8
        clip: true

        Image {
            id: image
            anchors.fill: parent
            source: poster.series ? poster.series.poster : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 400
            visible: status === Image.Ready
        }

        Text {
            visible: image.status !== Image.Ready && poster.showTitle
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                margins: 14
            }
            text: poster.series ? poster.series.title : ""
            color: "white"
            font.pixelSize: Math.max(13, Math.round(poster.width / 9))
            font.bold: true
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
        }
    }

    /* Header */
    RowLayout {
        id: header
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: root.margin
            rightMargin: root.margin
            topMargin: 18
        }
        spacing: 12

        /* Series page: back to all series; home: back to the video */
        BackArrow {
            visible: root.current !== null || root.hasFile
            tip: root.current !== null ? qsTr("All series") : qsTr("Back to video")
            onClicked: root.current !== null ? root.showSeries(null) : root.player.leaveLibrary()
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
            page: "anime"
            onHomeRequested: root.showSeries(null)
        }

        Item {
            Layout.fillWidth: true
        }


        /* Held cards waiting to be reviewed */
        Rectangle {
            id: reviewBadge
            signal clicked()
            visible: root.player.reviewCount > 0
            implicitWidth: reviewBadgeRow.implicitWidth + 24
            implicitHeight: 34
            radius: 17
            color: reviewBadgeArea.containsMouse ? "#3a3a3f" : "#222222"
            onClicked: root.player.openReview("")
            Row {
                id: reviewBadgeRow
                anchors.centerIn: parent
                spacing: 8
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    radius: 4
                    color: "#e5383b"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.player.reviewCount === 1 ? qsTr("1 card to review") :
                          qsTr("%1 cards to review").arg(root.player.reviewCount)
                    color: "#eeeeee"
                    font.pixelSize: 13
                }
            }
            MouseArea {
                id: reviewBadgeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: reviewBadge.clicked()
            }
        }

        /* Actions as icons */
        HeaderIcon {
            icon: "lucide-folder"
            tip: qsTr("Library folder…")
            onClicked: folderDialog.open()
        }

        HeaderIcon {
            icon: "lucide-refresh"
            tip: qsTr("Refresh")
            onClicked: {
                root.posterTried = ({});
                root.refresh();
            }
        }

        HeaderIcon {
            icon: "lucide-settings"
            tip: qsTr("Settings")
            onClicked: root.player.openOptions()
        }
    }

    /* Home: continue watching + poster grid */
    Flickable {
        id: homeFlick
        anchors {
            left: parent.left
            right: parent.right
            top: header.bottom
            bottom: parent.bottom
            topMargin: 22
        }
        visible: root.current === null
        clip: true
        contentWidth: width
        contentHeight: homeColumn.implicitHeight + 40
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { }

        Column {
            id: homeColumn
            x: root.margin
            width: homeFlick.width - 2 * root.margin
            spacing: 16

            /* No folder / nothing found */
            Column {
                visible: root.seriesList.length === 0
                spacing: 14
                topPadding: 40

                Text {
                    text: WatchHistory.libraryRoot.length === 0 ?
                              qsTr("Pick the folder that holds your anime (one folder per series).") :
                              qsTr("No videos found in %1.").arg(WatchHistory.libraryRoot)
                    color: root.dimColor
                    font.pixelSize: 17
                }

                PageButton {
                    active: true
                    text: qsTr("Choose folder…")
                    onClicked: folderDialog.open()
                }
            }

            /* Episodes whose log prompt was never answered */
            Rectangle {
                id: waitingBanner
                readonly property int count: root.player.toggl.waitingCount
                readonly property bool padSelected: root.padItem === waitingBanner
                function padActivate() { root.player.toggl.openWaiting(); }

                visible: count > 0
                width: Math.min(parent.width, 460)
                height: 46
                radius: 8
                color: waitingArea.containsMouse || padSelected ? "#3a2a2a" : "#2a1f1f"
                border.color: padSelected ? "white" : "#7a2a2b"
                border.width: padSelected ? 2 : 1

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 16
                    text: waitingBanner.count === 1 ?
                              qsTr("1 episode waiting to be logged ›") :
                              qsTr("%1 episodes waiting to be logged ›").arg(waitingBanner.count)
                    color: root.textColor
                    font.pixelSize: 15
                    font.bold: true
                }

                MouseArea {
                    id: waitingArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: waitingBanner.padActivate()
                }
            }

            Text {
                visible: root.continueItems.length > 0
                text: qsTr("Continue watching")
                color: root.textColor
                font.pixelSize: 21
                font.bold: true
            }

            Flow {
                id: continueFlow
                visible: root.continueItems.length > 0
                width: parent.width
                spacing: 18

                readonly property int columns: Math.max(1, Math.floor((width + spacing) / (250 * root.scale + spacing)))
                readonly property real cardWidth: (width - (columns - 1) * spacing) / columns

                Repeater {
                    id: continueRepeater
                    model: root.continueItems

                    /* Wide card: the poster as a 16:9 picture with the play
                     * button and the episode's progress on it, text below */
                    delegate: Rectangle {
                        id: card
                        required property var modelData

                        readonly property bool padSelected: root.padItem === card
                        function padActivate() { root.play(card.modelData.next, false); }

                        width: continueFlow.cardWidth
                        height: cardPicture.height + 2 * card.border.width
                        scale: cardArea.containsMouse || playArea.containsMouse ? 1.02 : 1
                        z: scale > 1 ? 1 : 0
                        Behavior on scale { NumberAnimation { duration: Theme.normal; easing.type: Theme.easing } }
                        radius: Theme.radiusCard
                        clip: true
                        color: cardArea.containsMouse || card.padSelected ? root.cardHover : root.cardColor
                        border.color: card.padSelected ? "white" :
                                      cardArea.containsMouse ? "#5a5a5a" : "transparent"
                        border.width: card.padSelected ? 2 : 1

                        MouseArea {
                            id: cardArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.showSeries(card.modelData)
                        }

                        Poster {
                            id: cardPicture
                            x: card.border.width
                            y: card.border.width
                            width: parent.width - 2 * card.border.width
                            height: Math.round(width * 9 / 16)
                            radius: 0
                            series: card.modelData
                        }

                        /* Darker towards the bottom, so the title sits on the art */
                        Rectangle {
                            anchors.fill: cardPicture
                            gradient: Gradient {
                                GradientStop { position: 0.35; color: "transparent" }
                                GradientStop { position: 1.0; color: "#e6000000" }
                            }
                        }

                        Chip {
                            visible: card.modelData.next !== null && card.modelData.next.rewatch === true
                            anchors {
                                left: cardPicture.left
                                top: cardPicture.top
                                margins: 10
                            }
                            text: qsTr("Rewatch")
                        }

                        /* The episode to resume (green while rewatching) */
                        Bar {
                            anchors {
                                left: cardPicture.left
                                right: cardPicture.right
                                bottom: cardPicture.bottom
                            }
                            radius: 0
                            color: "#66ffffff"
                            value: card.modelData.next && card.modelData.next.progress > 0 ?
                                       card.modelData.next.progress : 0
                            fill: Theme.accent
                        }

                        /* Play / resume straight away */
                        Rectangle {
                            id: playButton
                            anchors {
                                right: cardPicture.right
                                bottom: cardPicture.bottom
                                rightMargin: 12
                                bottomMargin: 14
                            }
                            width: 44
                            height: 44
                            radius: 22
                            color: playArea.containsMouse ? Theme.accentHover : Theme.accent
                            /* only on hover (or controller focus) */
                            opacity: cardArea.containsMouse || playArea.containsMouse || card.padSelected ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.fast } }

                            PlayGlyph {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: 2
                                width: 18
                                height: 20
                            }

                            MouseArea {
                                id: playArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.play(card.modelData.next, false)
                            }

                            ToolTip.visible: playArea.containsMouse
                            ToolTip.delay: 500
                            ToolTip.text: card.modelData.resume ? qsTr("Resume") : qsTr("Play")
                        }

                        Column {
                            id: cardText
                            anchors {
                                left: cardPicture.left
                                right: playButton.left
                                bottom: cardPicture.bottom
                                leftMargin: 14
                                rightMargin: 10
                                bottomMargin: 14
                            }
                            spacing: 3

                            Text {
                                width: parent.width
                                text: card.modelData.title
                                color: root.textColor
                                font.family: Theme.font
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: root.nextText(card.modelData)
                                color: "#d4d4d8"
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            Item {
                visible: root.continueItems.length > 0
                width: 1
                height: 6
            }

            Row {
                visible: root.seriesList.length > 0
                spacing: 8
                Text {
                    id: allSeriesTitle
                    text: qsTr("All series")
                    color: root.textColor
                    font.family: Theme.font
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.baseline: allSeriesTitle.baseline
                    text: root.seriesList.length === 1 ? qsTr("1 series") : qsTr("%1 series").arg(root.seriesList.length)
                    color: root.faintColor
                    font.family: Theme.font
                    font.pixelSize: Theme.caption
                }
            }

            Flow {
                width: parent.width
                spacing: 20

                Repeater {
                    id: tileRepeater
                    model: root.seriesList

                    delegate: Column {
                        id: tile
                        required property var modelData

                        readonly property bool padSelected: root.padItem === tile
                        function padActivate() { root.showSeries(tile.modelData); }

                        width: root.posterWidth
                        spacing: 8

                        Item {
                            width: root.posterWidth
                            height: Math.round(root.posterWidth * 1.5)
                            scale: tileArea.containsMouse ? 1.03 : 1
                            Behavior on scale { NumberAnimation { duration: Theme.normal; easing.type: Theme.easing } }

                            Poster {
                                anchors.fill: parent
                                series: tile.modelData
                            }

                            /* Watched part of the series */
                            Bar {
                                visible: tile.modelData.started && !tile.modelData.finished
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    bottom: parent.bottom
                                }
                                radius: 0
                                value: tile.modelData.watched / Math.max(1, tile.modelData.total)
                                color: "#99000000"
                                implicitHeight: 3
                            }

                            /* Finished */
                            Rectangle {
                                visible: tile.modelData.finished
                                anchors {
                                    right: parent.right
                                    top: parent.top
                                    margins: 10
                                }
                                width: 28
                                height: 28
                                radius: 14
                                color: root.doneColor

                                Text {
                                    anchors.centerIn: parent
                                    text: "✓"
                                    color: "#141414"
                                    font.pixelSize: 15
                                    font.bold: true
                                }
                            }

                            /* Hover: white outline */
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -3
                                radius: 8
                                color: "transparent"
                                border.color: "white"
                                border.width: 2
                                visible: tile.padSelected
                            }

                            MouseArea {
                                id: tileArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.showSeries(tile.modelData)
                            }
                        }

                        Text {
                            width: parent.width
                            text: tile.modelData.title
                            color: root.textColor
                            font.pixelSize: 14
                            font.bold: true
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: root.statusText(tile.modelData)
                            color: tile.modelData.finished ? root.doneColor : root.faintColor
                            font.family: Theme.font
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    /* Series page */
    Flickable {
        id: seriesFlick
        anchors {
            left: parent.left
            right: parent.right
            top: header.bottom
            bottom: parent.bottom
            topMargin: 14
        }
        visible: root.current !== null
        clip: true
        contentWidth: width
        contentHeight: seriesColumn.implicitHeight + 40
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { }

        /* UI refresh: the poster, blurred, behind the top of the page */
        Item {
            id: heroBackdrop
            x: 0
            y: -14
            width: seriesFlick.width
            height: Math.round(380 * root.scale)
            clip: true

            Image {
                id: heroImage
                anchors.fill: parent
                source: root.current ? root.current.poster : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 400
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: heroImage
                visible: heroImage.status === Image.Ready
                blurEnabled: true
                blurMax: 64
                blur: 1.0
                saturation: -0.1
                opacity: 0.35
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Theme.bg }
                }
            }
        }

        Column {
            id: seriesColumn
            x: root.margin
            width: seriesFlick.width - 2 * root.margin
            spacing: 10

            /* Poster + title + actions */
            RowLayout {
                width: parent.width
                spacing: 26

                Poster {
                    Layout.preferredWidth: Math.round(150 * root.scale)
                    Layout.preferredHeight: Math.round(225 * root.scale)
                    Layout.alignment: Qt.AlignTop
                    series: root.current
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 8

                    Row {
                        readonly property var mal: root.malFor(root.current)
                        visible: mal !== null || (root.current !== null && root.current.next !== null && root.current.next.rewatch === true)
                        spacing: 6
                        Chip {
                            visible: root.current !== null && root.current.next !== null && root.current.next.rewatch === true
                            text: qsTr("Rewatch")
                        }
                        Chip {
                            visible: parent.mal !== null
                            tone: "accent"
                            text: parent.mal ? qsTr("%1 on MAL").arg(Mal.STATUS_LABELS[parent.mal.status] ?? parent.mal.status) : ""
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.current ? root.current.title : ""
                        color: root.textColor
                        font.family: Theme.font
                        font.pixelSize: 32
                        font.weight: Font.Bold
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.current && root.current.native !== root.current.title ? root.current.native : ""
                        color: root.dimColor
                        font.pixelSize: 17
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: root.current !== null && (root.current.loose || root.showFolderName)
                        text: root.current ? (root.current.loose ?
                                                  qsTr("Loose files in the library folder") :
                                                  root.current.folderName) : ""
                        color: root.faintColor
                        font.pixelSize: 12
                        elide: Text.ElideMiddle
                    }

                    /* ★ 7.9 · TV · 131 eps · 2015 · Last watched today */
                    Text {
                        Layout.topMargin: 2
                        Layout.fillWidth: true
                        readonly property var mal: root.malFor(root.current)
                        text: {
                            const c = root.current;
                            if (!c) {
                                return "";
                            }
                            const parts = [];
                            const m = mal;
                            if (m) {
                                if (m.mean) parts.push("★ " + Number(m.mean).toFixed(1));
                                if (m.mediaType) parts.push(m.mediaType === "tv" ? "TV" : m.mediaType.toUpperCase().replace("_", " "));
                                if (m.episodes > 0) parts.push(qsTr("%1 eps").arg(m.episodes));
                                if (m.year) parts.push(String(m.year));
                            } else if (c.total === 0) {
                                parts.push(qsTr("Extras only"));
                            } else {
                                parts.push(c.total === 1 ? qsTr("1 file") : qsTr("%1 files").arg(c.total));
                            }
                            if (c.lastDate > 0) {
                                parts.push(qsTr("Last watched %1").arg(Library.formatDate(c.lastDate)));
                            }
                            return parts.join("   ·   ");
                        }
                        color: root.dimColor
                        font.family: Theme.font
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }

                    Row {
                        Layout.topMargin: 8
                        spacing: 12

                        PageButton {
                            visible: root.current !== null && root.current.next !== null
                            active: true
                            fontSize: 15
                            implicitHeight: 44
                            playIcon: true
                            text: root.current && root.current.next ?
                                      (root.current.resume ?
                                           qsTr("Resume %1 at %2").arg(root.current.next.short).arg(Library.formatTime(root.current.next.pos)) :
                                           qsTr("Play %1").arg(root.current.next.short)) : ""
                            onClicked: root.play(root.current.next, false)
                        }

                        /* Rename / Change poster moved into one ⋯ menu */
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 44
                            height: 44
                            outlined: true
                            icon: "lucide-more"
                            tooltip: qsTr("More")
                            onClicked: seriesMenu.popup()
                        }

                        /* Series progress, labelled: episode you're on / MAL's count */
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property var mal: root.malFor(root.current)
                            readonly property int done: mal ? mal.watched : (root.current ? root.current.watched : 0)
                            readonly property int total: mal ? mal.episodes : (root.current ? root.current.total : 0)
                            visible: total > 0 || mal !== null
                            leftPadding: 8
                            spacing: 5
                            Text {
                                textFormat: Text.StyledText
                                text: qsTr("Series progress") + "  <font color='" + Theme.text + "'><b>" +
                                      parent.done + " / " + (parent.total > 0 ? parent.total : "?") + "</b></font>"
                                color: root.faintColor
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                            Bar {
                                width: 180
                                implicitHeight: 3
                                color: "#1affffff"
                                fill: Theme.accent
                                value: parent.total > 0 ? parent.done / parent.total : 0
                            }
                        }

                    }
                }
            }

            Repeater {
                id: sectionRepeater
                model: root.current ? root.current.sections : []

                delegate: Column {
                    id: section
                    required property var modelData

                    /* Deleted (watched) episodes count but aren't listed */
                    readonly property var shown: modelData.episodes.filter(e => !e.ghost)
                    property alias rows: rowsRepeater

                    visible: shown.length > 0
                    width: seriesColumn.width
                    spacing: 4

                    Text {
                        visible: section.modelData.title.length > 0
                        topPadding: 16
                        bottomPadding: 4
                        text: section.modelData.title
                        color: section.modelData.extra ? root.dimColor : root.textColor
                        font.pixelSize: 19
                        font.bold: true
                    }

                    Row {
                        visible: section.modelData.title.length === 0
                        topPadding: 18
                        bottomPadding: 6
                        spacing: 8
                        Text {
                            id: episodesTitle
                            text: qsTr("Episodes")
                            color: root.textColor
                            font.family: Theme.font
                            font.pixelSize: 20
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.baseline: episodesTitle.baseline
                            text: qsTr("in your folder")
                            color: root.faintColor
                            font.family: Theme.font
                            font.pixelSize: Theme.caption
                        }
                    }

                    /* Episodes as a grid of tiles: a whole season at once */
                    Flow {
                        id: episodeFlow
                        width: section.width
                        spacing: 8

                        readonly property int columns: Math.max(2, Math.floor((width + spacing) / (180 * root.scale + spacing)))
                        readonly property real tileWidth: (width - (columns - 1) * spacing) / columns

                        Repeater {
                            id: rowsRepeater
                            model: section.shown

                            delegate: Rectangle {
                                id: episodeRow
                                required property var modelData

                                readonly property var episode: modelData
                                readonly property bool isNext: !!(root.current && root.current.next &&
                                                                  root.current.next.key === episode.key)
                                readonly property bool padSelected: root.padItem === episodeRow
                                function padActivate() { root.play(episodeRow.episode, false); }

                                width: episodeFlow.tileWidth
                                height: Math.round(96 * root.scale)
                                radius: Theme.radiusCard
                                opacity: episodeRow.episode.done && episodeRow.episode.progress === 0 &&
                                         !episodeArea.containsMouse ? 0.65 : 1
                                color: episodeArea.containsMouse || episodeRow.padSelected || episodeRow.isNext ? root.cardHover : root.cardColor
                                border.color: episodeRow.padSelected ? "white" :
                                              episodeRow.isNext ? root.accent : "transparent"
                                border.width: 2

                                MouseArea {
                                    id: episodeArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            episodeMenu.openFor(episodeRow.episode);
                                        } else {
                                            root.play(episodeRow.episode, false);
                                        }
                                    }
                                }

                                /* Episode number (or the label for extras) */
                                Text {
                                    id: numberText
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        top: parent.top
                                        leftMargin: 12
                                        rightMargin: 12
                                        topMargin: plain ? Math.round(16 * root.scale) : 30
                                    }
                                    horizontalAlignment: plain ? Text.AlignHCenter : Text.AlignLeft
                                    readonly property bool plain: episodeRow.episode.num !== null &&
                                                                  episodeRow.episode.num !== undefined
                                    text: plain ? Library.formatNumber(episodeRow.episode.num) : episodeRow.episode.label
                                    color: episodeRow.episode.done ? root.faintColor : root.textColor
                                    font.family: Theme.font
                                    font.pixelSize: plain ? Math.round(26 * root.scale) : 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: plain ? Text.NoWrap : Text.Wrap
                                }

                                /* Watched tick: click to toggle */
                                Rectangle {
                                    id: tick
                                    anchors {
                                        right: parent.right
                                        top: parent.top
                                        rightMargin: 10
                                        topMargin: 10
                                    }
                                    readonly property bool showDone: episodeRow.episode.done && episodeRow.episode.progress === 0
                                    width: tick.showDone ? tickLabel.implicitWidth + 14 : 20
                                    height: 20
                                    radius: 10
                                    visible: tick.showDone || episodeArea.containsMouse || tickArea.containsMouse
                                    color: tick.showDone ? "#2646d369" : "transparent"
                                    border.color: tick.showDone ? "transparent" :
                                                  tickArea.containsMouse ? root.textColor : "#4a4a4a"
                                    border.width: tick.showDone ? 0 : 2

                                    Text {
                                        id: tickLabel
                                        anchors.centerIn: parent
                                        text: tick.showDone ? "✓ " + qsTr("Watched") : "✓"
                                        color: tick.showDone ? root.doneColor : root.dimColor
                                        font.family: Theme.font
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        id: tickArea
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: WatchHistory.setWatched([episodeRow.episode.key], !episodeRow.episode.done)
                                    }

                                    ToolTip.visible: tickArea.containsMouse
                                    ToolTip.delay: 600
                                    ToolTip.text: episodeRow.episode.done ? qsTr("Mark unwatched") : qsTr("Mark watched")
                                }

                                /* Status at the bottom: up next / time left / watched date */
                                Text {
                                    anchors {
                                        left: parent.left
                                        right: moreText.left
                                        bottom: progressBar.visible ? progressBar.top : parent.bottom
                                        leftMargin: 12
                                        rightMargin: 4
                                        bottomMargin: progressBar.visible ? 5 : 8
                                    }
                                    readonly property string status: episodeRow.isNext && !(root.current && root.current.resume) ? qsTr("up next") :
                                          episodeRow.episode.progress > 0 ?
                                              qsTr("%1 left").arg(Library.formatTime(episodeRow.episode.dur - episodeRow.episode.pos)) :
                                          episodeRow.episode.done ?
                                              Library.formatDate(episodeRow.episode.watchedDate) : ""
                                    textFormat: Text.StyledText
                                    text: (numberText.plain ? qsTr("Episode %1").arg(numberText.text) : "") +
                                          (status.length > 0 ? (numberText.plain ? "  " : "") +
                                              "<font color='" + (episodeRow.isNext ? "#ff8a8c" : Theme.text3) + "'>" + status + "</font>" : "")
                                    color: root.dimColor
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }

                                Text {
                                    id: moreText
                                    anchors {
                                        right: parent.right
                                        bottom: progressBar.visible ? progressBar.top : parent.bottom
                                        rightMargin: 10
                                        bottomMargin: progressBar.visible ? 1 : 3
                                    }
                                    text: "⋯"
                                    color: moreArea.containsMouse ? root.textColor : root.dimColor
                                    font.pixelSize: 22
                                    font.bold: true

                                    MouseArea {
                                        id: moreArea
                                        anchors.fill: parent
                                        anchors.margins: -8
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: episodeMenu.openFor(episodeRow.episode)
                                    }
                                }

                                /* Started episodes: progress along the bottom */
                                Bar {
                                    id: progressBar
                                    visible: episodeRow.episode.progress > 0
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        bottom: parent.bottom
                                        margins: 8
                                    }
                                    implicitHeight: 3
                                    value: episodeRow.episode.progress
                                    fill: Theme.accent
                                }

                                ToolTip.visible: episodeArea.containsMouse && !tickArea.containsMouse && !moreArea.containsMouse
                                ToolTip.delay: 1200
                                ToolTip.text: episodeRow.episode.rel
                            }
                        }
                    }
                }
            }
        }
    }

    DarkMenu {
        id: seriesMenu
        Action { text: qsTr("Rename…"); onTriggered: renameDialog.openFor(root.current) }
        Action { text: qsTr("Change poster…"); onTriggered: posterDialog.openFor(root.current) }
    }

    DarkMenu {
        id: episodeMenu

        property var episode: null

        function openFor(episode) {
            episodeMenu.episode = episode;
            episodeMenu.popup();
        }

        Action {
            text: qsTr("Play from the start")
            onTriggered: root.play(episodeMenu.episode, true)
        }

        Action {
            text: episodeMenu.episode && episodeMenu.episode.done ? qsTr("Mark unwatched") : qsTr("Mark watched")
            onTriggered: WatchHistory.setWatched([episodeMenu.episode.key], !episodeMenu.episode.done)
        }

        Action {
            enabled: episodeMenu.episode !== null && !episodeMenu.episode.extra
            text: qsTr("Mark watched up to here")
            onTriggered: WatchHistory.setWatched(Library.keysUpTo(root.current, episodeMenu.episode), true)
        }
    }

    FolderDialog {
        id: folderDialog
        title: qsTr("Anime folder (one folder per series)")
        currentFolder: WatchHistory.libraryRoot.length > 0 ? "file:///" + WatchHistory.libraryRoot : ""
        onAccepted: WatchHistory.libraryRoot = WatchHistory.localPath(folderDialog.selectedFolder)
    }

    Dialog {
        id: renameDialog

        property string key: ""

        function openFor(series) {
            renameDialog.key = series.key;
            nameField.text = series.title;
            renameDialog.open();
            nameField.selectAll();
            nameField.forceActiveFocus();
        }

        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 480)
        modal: true
        title: qsTr("Series name")
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAboutToShow: Utils.modalDialogs += 1
        onClosed: {
            Utils.modalDialogs -= 1;
            root.forceActiveFocus();
        }
        onAccepted: WatchHistory.setName(renameDialog.key, nameField.text)

        ColumnLayout {
            anchors.fill: parent

            TextField {
                id: nameField
                Layout.fillWidth: true
                onAccepted: renameDialog.accept()
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Label.WordWrap
                text: qsTr("Leave it empty to go back to the name from the folder.")
                color: MementoPalette.placeholderText
            }
        }
    }

    /* Pick the AniList entry (poster + Japanese title) for a series */
    Dialog {
        id: posterDialog

        property string key: ""
        property var results: []
        property string error: ""
        property bool searching: false
        property var selected: null

        function openFor(series) {
            posterDialog.key = series.key;
            posterDialog.results = [];
            posterDialog.error = "";
            posterDialog.selected = null;
            posterField.text = series.guess;
            posterDialog.open();
            posterDialog.search();
        }

        function search() {
            posterDialog.searching = true;
            posterDialog.error = "";
            WatchHistory.searchAniList(posterField.text, "pick");
        }

        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 820)
        height: Math.min(parent.height - 40, 640)
        modal: true
        title: qsTr("Poster from AniList")
        onAboutToShow: Utils.modalDialogs += 1
        onClosed: {
            Utils.modalDialogs -= 1;
            root.forceActiveFocus();
        }

        Connections {
            target: WatchHistory
            function onAniListResults(tag, success, results, error) {
                if (tag !== "pick") {
                    return;
                }
                posterDialog.searching = false;
                posterDialog.results = results;
                posterDialog.error = success ? (results.length === 0 ? qsTr("Nothing found.") : "") : error;
            }
        }

        footer: DialogButtonBox {
            Button {
                text: qsTr("Use this")
                highlighted: true
                enabled: posterDialog.selected !== null
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
                onClicked: {
                    WatchHistory.setMedia(posterDialog.key, posterDialog.selected);
                    posterDialog.close();
                }
            }
            Button {
                text: qsTr("No poster")
                DialogButtonBox.buttonRole: DialogButtonBox.ActionRole
                onClicked: {
                    WatchHistory.setMedia(posterDialog.key, { none: true });
                    posterDialog.close();
                }
            }
            Button {
                text: qsTr("Cancel")
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
                onClicked: posterDialog.close()
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: posterField
                    Layout.fillWidth: true
                    onAccepted: posterDialog.search()
                }
                Button {
                    text: posterDialog.searching ? qsTr("Searching…") : qsTr("Search")
                    enabled: !posterDialog.searching
                    onClicked: posterDialog.search()
                }
            }

            Label {
                visible: posterDialog.error.length > 0
                color: "#e06c6c"
                text: posterDialog.error
            }

            GridView {
                id: posterGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                cellWidth: 150
                cellHeight: 290
                model: posterDialog.results
                ScrollBar.vertical: ScrollBar { }

                delegate: Item {
                    id: result
                    required property var modelData
                    width: posterGrid.cellWidth
                    height: posterGrid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 6
                        color: posterDialog.selected && posterDialog.selected.id === result.modelData.id ?
                                   "#3a2a2a" : (resultArea.containsMouse ? "#2b2b2b" : "transparent")
                        border.color: posterDialog.selected && posterDialog.selected.id === result.modelData.id ?
                                          root.accent : "transparent"
                        border.width: 2
                    }

                    Column {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 4

                        Image {
                            width: parent.width
                            height: width * 1.45
                            source: result.modelData.posterUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 260
                        }
                        Label {
                            width: parent.width
                            text: result.modelData.title
                            font.bold: true
                            font.pixelSize: 12
                            wrapMode: Label.WordWrap
                            maximumLineCount: 2
                            elide: Label.ElideRight
                        }
                        Label {
                            width: parent.width
                            opacity: 0.7
                            font.pixelSize: 11
                            elide: Label.ElideRight
                            text: [result.modelData.format, result.modelData.year > 0 ? result.modelData.year : "",
                                   result.modelData.episodes > 0 ? qsTr("%1 eps").arg(result.modelData.episodes) : ""]
                                  .filter(x => String(x).length > 0).join(" · ")
                        }
                    }

                    MouseArea {
                        id: resultArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: posterDialog.selected = result.modelData
                        onDoubleClicked: {
                            WatchHistory.setMedia(posterDialog.key, result.modelData);
                            posterDialog.close();
                        }
                    }
                }
            }
        }
    }
}
