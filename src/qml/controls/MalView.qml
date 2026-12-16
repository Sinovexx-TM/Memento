import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Ripose.Memento

import "../util/Mal.js" as Mal

/* Your MyAnimeList list inside Memento: episode −/+1 and status changes go
 * straight to MAL. Covers the player while open. UI refresh (Dec 2026):
 * pill tabs with muted counts, search + sort, icon buttons, rows with a
 * progress bar, useful meta instead of the status word, ⋯ menu, ▶ for
 * shows with files in the Library. */
Rectangle {
    id: root

    required property var player

    property var list: []
    property string filter: "watching"
    property string error: ""
    property bool loading: false
    property string query: ""
    /* updated, title, airing, score */
    property string sort: String(WatchHistory.option("anime-list-sort", "updated"))
    /* MAL ids with files in the Library (filled on open) */
    property var local: ({})

    readonly property bool hasFile: (root.player.state.path ?? "").length > 0
    readonly property var sortLabels: ({
        updated: qsTr("Last updated"), title: qsTr("Title"),
        airing: qsTr("Airing day"), score: qsTr("Score")
    })
    readonly property var dayOrder: ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    readonly property var shown: {
        const q = Mal.norm(root.query);
        const today = (new Date().getDay() + 6) % 7;
        const dayRank = e => {
            const d = root.dayOrder.indexOf(e.broadcastDay ?? "");
            return e.airing && d >= 0 ? (d - today + 7) % 7 : 99;
        };
        return root.list
            .filter(e => e.onList !== false && (root.filter === "all" || e.status === root.filter))
            .filter(e => q.length === 0 || Mal.titlesOf(e).some(t => Mal.norm(t).indexOf(q) >= 0))
            .sort((a, b) => {
                if (root.sort === "updated") {
                    const d = String(b.updatedAt ?? "").localeCompare(String(a.updatedAt ?? ""));
                    if (d !== 0) return d;
                } else if (root.sort === "airing") {
                    const d = dayRank(a) - dayRank(b);
                    if (d !== 0) return d;
                } else if (root.sort === "score") {
                    const d = (b.mean ?? 0) - (a.mean ?? 0);
                    if (d !== 0) return d;
                }
                return a.title.localeCompare(b.title, undefined, { sensitivity: "base" });
            });
    }

    visible: false
    color: Theme.bg

    function open() {
        root.list = MalClient.cachedList();
        root.visible = true;
        root.forceActiveFocus();
        root.player.watchTracker.leave();
        root.findLocal();
        root.reload();
    }

    /* Back to the video (one of the Library's tabs: Player.leaveLibrary) */
    function close() {
        root.player.leaveLibrary();
    }

    function findLocal() {
        const ids = {};
        for (const key of Object.keys(MalClient.matches())) {
            const id = MalClient.matches()[key].id;
            if (id && ids[id] === undefined) {
                ids[id] = root.player.hasLocalMal(id);
            }
        }
        root.local = ids;
    }

    function reload() {
        if (!MalClient.loggedIn) {
            root.error = qsTr("Not logged in. Settings > Tracking > MyAnimeList.");
            return;
        }
        root.loading = true;
        root.error = "";
        MalClient.fetchList();
    }

    function send(entry, fields) {
        root.error = "";
        MalClient.updateEntry(entry.id, entry.title, fields);
    }

    function setSort(key) {
        root.sort = key;
        WatchHistory.setOption("anime-list-sort", key);
    }

    /* "Ep 6 · Sat" for airing shows, otherwise "TV · 2023 · ★ 8.1" */
    function metaOf(e) {
        const parts = [];
        if (e.ja) {
            parts.push(e.ja);
        }
        if (e.airing && e.broadcastDay) {
            const day = e.broadcastDay.charAt(0).toUpperCase() + e.broadcastDay.slice(1, 3);
            parts.push(qsTr("Ep %1 airs %2").arg(e.watched + 1).arg(day));
        } else {
            if (e.mediaType) {
                parts.push(e.mediaType === "tv" ? "TV" : e.mediaType.toUpperCase().replace("_", " "));
            }
            if (e.year) {
                parts.push(String(e.year));
            }
            if (e.mean) {
                parts.push("★ " + Number(e.mean).toFixed(1));
            }
        }
        return parts.join("  ·  ");
    }

    Connections {
        target: MalClient
        function onListReady(success, entries, error) {
            root.loading = false;
            if (success || root.list.length === 0) {
                root.list = entries;
            }
            if (!success && root.visible) {
                root.error = error;
            }
        }
        function onEntryUpdated(animeId) {
            if (root.visible) {
                root.list = MalClient.cachedList();
            }
        }
        function onUpdateFinished(success, error) {
            if (root.visible && !success) {
                root.error = error + " " + qsTr("(kept, press Retry)");
            }
        }
    }

    Keys.onEscapePressed: root.close()

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        cursorShape: Qt.ArrowCursor
        onWheel: wheel => wheel.accepted = true
    }

    ColumnLayout {
        anchors {
            fill: parent
            leftMargin: Theme.pageMargin
            rightMargin: Theme.pageMargin
            topMargin: 18
            bottomMargin: 12
        }
        spacing: Theme.s4

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.s3

            BackArrow {
                visible: root.hasFile
                tip: qsTr("Back to video")
                onClicked: root.close()
            }
            Text {
                text: qsTr("Library")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.pageTitle
                font.weight: Font.DemiBold
            }
            LibraryTabs {
                Layout.leftMargin: 10
                player: root.player
                page: "animeList"
            }
            /* Sync state: a turning icon while loading or sending */
            Row {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.s2
                spacing: 6
                Image {
                    visible: root.loading || MalClient.busy
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    height: 14
                    sourceSize: Qt.size(28, 28)
                    source: Utils.toImageProvider("lucide-refresh", Theme.text3)
                    RotationAnimation on rotation {
                        from: 0
                        to: 360
                        duration: 1000
                        loops: Animation.Infinite
                        running: root.loading || MalClient.busy
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.loading ? qsTr("Syncing with MAL…") :
                          MalClient.busy ? qsTr("Sending…") :
                          MalClient.pendingCount > 0 ? qsTr("%1 waiting").arg(MalClient.pendingCount) : ""
                    color: Theme.text3
                    font.family: Theme.font
                    font.pixelSize: Theme.caption
                }
            }
            PageButton {
                visible: MalClient.pendingCount > 0 && !MalClient.busy
                text: qsTr("Retry")
                onClicked: { root.error = ""; MalClient.retryPending(); }
            }
            IconButton {
                icon: "lucide-refresh"
                tooltip: qsTr("Refresh from MyAnimeList")
                onClicked: root.reload()
            }
            IconButton {
                icon: "lucide-external"
                tooltip: qsTr("Open your list on MyAnimeList")
                onClicked: MalClient.openUrl("https://myanimelist.net/animelist/" + MalClient.userName)
            }
            IconButton {
                icon: "lucide-settings"
                tooltip: qsTr("Settings")
                onClicked: root.player.openOptions()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.s3

            SegmentedTabs {
                current: root.filter
                model: [
                    { key: "watching", label: qsTr("Watching") },
                    { key: "plan_to_watch", label: qsTr("Plan to watch") },
                    { key: "on_hold", label: qsTr("On hold") },
                    { key: "completed", label: qsTr("Completed") },
                    { key: "dropped", label: qsTr("Dropped") },
                    { key: "all", label: qsTr("All") }
                ].map(t => Object.assign(t, {
                    count: t.key === "all" ? root.list.filter(e => e.onList !== false).length :
                                             root.list.filter(e => e.status === t.key).length
                }))
                onPicked: key => root.filter = key
            }
            Item { Layout.fillWidth: true }
            SearchField {
                Layout.preferredWidth: 240
                placeholder: qsTr("Search %1 titles").arg(root.list.filter(e => e.onList !== false).length)
                onTextChanged: root.query = text
            }
            PageButton {
                text: root.sortLabels[root.sort] + "  ▾"
                onClicked: sortMenu.popup()
            }
        }

        Text {
            visible: root.error.length > 0
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.danger
            font.family: Theme.font
            text: root.error
        }

        /* Loading with nothing cached yet: placeholder rows */
        Column {
            visible: root.loading && root.list.length === 0
            Layout.fillWidth: true
            spacing: Theme.s2
            Repeater {
                model: 6
                Skeleton {
                    width: parent.width
                    height: 84
                }
            }
        }

        ListView {
            id: listView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Theme.s2
            model: root.shown
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { }

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property var entry: modelData
                readonly property bool hot: rowHover.hovered

                width: listView.width - 12
                height: 84
                radius: Theme.radiusCard
                color: row.hot ? Theme.raised : Theme.surface
                border.width: 1
                border.color: Theme.border

                Behavior on color { ColorAnimation { duration: Theme.fast } }

                HoverHandler {
                    id: rowHover
                }

                MalCover {
                    id: rowCover
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin: 8
                    }
                    kind: "anime"
                    entryId: row.entry.id
                    picture: row.entry.picture ?? ""
                }

                ColumnLayout {
                    anchors {
                        left: rowCover.right
                        right: controlsRow.left
                        verticalCenter: parent.verticalCenter
                        leftMargin: Theme.s4
                        rightMargin: Theme.s4
                    }
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.s2
                        Text {
                            Layout.fillWidth: implicitWidth > width
                            Layout.maximumWidth: implicitWidth
                            text: row.entry.title
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.rowTitle
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Chip {
                            visible: row.entry.airing === true
                            text: qsTr("Airing")
                            tone: "accent"
                        }
                        Chip {
                            visible: row.entry.rewatching === true
                            text: qsTr("Rewatch")
                        }
                        Item { Layout.fillWidth: true }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.metaOf(row.entry)
                        color: Theme.text2
                        font.family: Theme.font
                        font.pixelSize: Theme.caption
                        elide: Text.ElideRight
                    }
                    /* Watched / total; hidden when the total isn't known */
                    Rectangle {
                        visible: row.entry.episodes > 0
                        Layout.preferredWidth: 220
                        Layout.topMargin: 2
                        height: 4
                        radius: 2
                        color: "#14ffffff"
                        Rectangle {
                            height: parent.height
                            radius: parent.radius
                            width: parent.width * Math.min(1, row.entry.watched / Math.max(1, row.entry.episodes))
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: Theme.normal; easing.type: Theme.easing } }
                        }
                    }
                }

                Row {
                    id: controlsRow
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        rightMargin: Theme.s3
                    }
                    spacing: Theme.s2

                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.local[row.entry.id] === true
                        icon: "lucide-play"
                        iconSize: 16
                        tooltip: qsTr("Play from your Library")
                        onClicked: root.player.playMal(row.entry.id)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 72
                        horizontalAlignment: Text.AlignRight
                        textFormat: Text.StyledText
                        text: "<b>" + row.entry.watched + "</b><font color='" + Theme.text3 + "'> / " +
                              (row.entry.episodes > 0 ? row.entry.episodes : "?") + "</font>"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 14
                    }
                    PageButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "−"
                        opacity: !enabled ? 0.4 : row.hot ? 1 : 0.6
                        enabled: row.entry.watched > 0 && !MalClient.busy
                        onClicked: root.send(row.entry, Mal.manualCount(row.entry, row.entry.watched - 1, Mal.today()))
                    }
                    PageButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "+1"
                        opacity: !enabled ? 0.4 : row.hot ? 1 : 0.6
                        enabled: !MalClient.busy &&
                                 (row.entry.episodes === 0 || row.entry.watched < row.entry.episodes)
                        onClicked: root.send(row.entry, Mal.manualCount(row.entry, row.entry.watched + 1, Mal.today()))
                    }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "lucide-more"
                        tooltip: qsTr("More")
                        onClicked: rowMenu.openFor(row.entry)
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.shown.length === 0 && !root.loading
                text: root.query.length > 0 ? qsTr("No titles match “%1”.").arg(root.query) : qsTr("Nothing here.")
                color: Theme.text3
                font.family: Theme.font
                font.pixelSize: Theme.rowTitle
            }
        }
    }

    DarkMenu {
        id: sortMenu
        Action { text: root.sortLabels.updated; onTriggered: root.setSort("updated") }
        Action { text: root.sortLabels.title; onTriggered: root.setSort("title") }
        Action { text: root.sortLabels.airing; onTriggered: root.setSort("airing") }
        Action { text: root.sortLabels.score; onTriggered: root.setSort("score") }
    }

    /* ⋯ on a row: status, score, MAL page */
    DarkMenu {
        id: rowMenu
        property var entry: null

        function openFor(entry) {
            rowMenu.entry = entry;
            rowMenu.popup();
        }

        Action { text: qsTr("Set status…"); enabled: !MalClient.busy; onTriggered: statusMenu.openFor(rowMenu.entry) }
        Action { text: qsTr("Set score…"); enabled: !MalClient.busy; onTriggered: scoreMenu.openFor(rowMenu.entry) }
        Action {
            text: qsTr("Open on MyAnimeList")
            onTriggered: MalClient.openUrl("https://myanimelist.net/anime/" + rowMenu.entry.id)
        }
    }

    DarkMenu {
        id: statusMenu
        property var entry: null

        function openFor(entry) {
            statusMenu.entry = entry;
            statusMenu.popup();
        }

        function set(status) {
            const e = statusMenu.entry;
            const fields = { status: status };
            if (status === "completed" && e.episodes > 0) {
                fields.num_watched_episodes = e.episodes;
            }
            if (status === "completed" && !e.finishDate) {
                fields.finish_date = Mal.today();
            }
            if (status === "watching" && !e.startDate) {
                fields.start_date = Mal.today();
            }
            root.send(e, fields);
        }

        Action { text: qsTr("Watching"); onTriggered: statusMenu.set("watching") }
        Action { text: qsTr("Completed"); onTriggered: statusMenu.set("completed") }
        Action { text: qsTr("On Hold"); onTriggered: statusMenu.set("on_hold") }
        Action { text: qsTr("Dropped"); onTriggered: statusMenu.set("dropped") }
        Action { text: qsTr("Plan to Watch"); onTriggered: statusMenu.set("plan_to_watch") }
    }

    DarkMenu {
        id: scoreMenu
        property var entry: null

        function openFor(entry) {
            scoreMenu.entry = entry;
            scoreMenu.popup();
        }

        function label(n) {
            return (n === 0 ? qsTr("No score") : String(n)) +
                   ((scoreMenu.entry?.score ?? 0) === n ? "  ✓" : "");
        }

        function set(n) {
            root.send(scoreMenu.entry, { score: n });
        }

        Action { text: scoreMenu.label(10); onTriggered: scoreMenu.set(10) }
        Action { text: scoreMenu.label(9); onTriggered: scoreMenu.set(9) }
        Action { text: scoreMenu.label(8); onTriggered: scoreMenu.set(8) }
        Action { text: scoreMenu.label(7); onTriggered: scoreMenu.set(7) }
        Action { text: scoreMenu.label(6); onTriggered: scoreMenu.set(6) }
        Action { text: scoreMenu.label(5); onTriggered: scoreMenu.set(5) }
        Action { text: scoreMenu.label(4); onTriggered: scoreMenu.set(4) }
        Action { text: scoreMenu.label(3); onTriggered: scoreMenu.set(3) }
        Action { text: scoreMenu.label(2); onTriggered: scoreMenu.set(2) }
        Action { text: scoreMenu.label(1); onTriggered: scoreMenu.set(1) }
        Action { text: scoreMenu.label(0); onTriggered: scoreMenu.set(0) }
    }
}
