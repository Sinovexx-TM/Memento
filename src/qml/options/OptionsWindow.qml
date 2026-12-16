import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Ripose.Memento

/* Settings, as a page inside Memento: menu on the left with a search box
 * and the sections in groups, the section on the right. There's no Apply:
 * MementoSettings saves each change by itself (a "Saved · Undo" note shows),
 * and the Anki config, keybinds and audio sources are written when this
 * closes. Search hides the boxes that don't match and labels the rest with
 * where they live. show()/raise()/requestActivate() kept for old callers. */
Popup {
    id: root

    /* Set by whoever opens it: a still of the current video for the
     * subtitle preview, or "" */
    property string frame: ""

    readonly property color red: "#e50914"

    parent: Overlay.overlay
    x: 0
    y: 0
    width: parent ? parent.width : 1100
    height: parent ? parent.height : 800
    modal: true
    dim: false
    focus: true
    padding: 0
    leftPadding: 0
    rightPadding: 0
    topPadding: 0
    bottomPadding: 0
    margins: 0
    /* The Windows 11 style leaves room for a shadow around popups */
    leftInset: 0
    topInset: 0
    rightInset: 0
    bottomInset: 0
    closePolicy: Popup.NoAutoClose

    /* Red instead of Windows blue for every switch, box and field inside */
    palette.accent: root.red
    palette.highlight: root.red

    property Item focusBefore: null

    function show() {
        if (root.opened) {
            return;
        }
        const win = root.parent ? root.parent.Window.window : null;
        root.focusBefore = win ? win.activeFocusItem : null;
        root.open();
    }

    function raise() { }

    function requestActivate() {
        settings.forceActiveFocus();
    }

    /* Open the section with this key ("manga", "subtitles", ...); "" or an
     * unknown key opens the start page */
    function showSection(key) {
        settings.currentPage = settings.indexOf(key);
    }

    /* Counts as a dialog: no hover pause/resume or controller moves behind it */
    onVisibleChanged: Utils.modalDialogs = Math.max(0, Utils.modalDialogs + (visible ? 1 : -1))

    onOpened: {
        searchField.text = "";
        settings.forceActiveFocus();
        settings.pageShown();
    }

    onClosed: {
        MementoSettings.write();
        AnkiConfig.write();
        toast.visible = false;
        if (root.focusBefore) {
            root.focusBefore.forceActiveFocus();
        }
        root.focusBefore = null;
    }

    background: Rectangle {
        color: "#141414"
    }

    /* Esc closes (only when nothing inside used the key, e.g. a keybind
     * being recorded) */
    contentItem: FocusScope {
        id: settings
        focus: true
        Keys.onEscapePressed: root.close()

        /* Sections and their groups; pageIndex is the position in the
         * stack, sub marks an entry that belongs to the one above it */
        readonly property var groups: [
            { title: "", pages: [
                { key: "home", text: qsTr("Overview"), icon: "settings", pageIndex: 0 }
            ] },
            { title: qsTr("Watching"), pages: [
                { key: "player", text: qsTr("Player & controls"), icon: "window", pageIndex: 1 },
                { key: "subtitles", text: qsTr("Subtitles"), icon: "subtitles", pageIndex: 2 },
                { key: "lookups", text: qsTr("Lookups"), icon: "search", pageIndex: 3 },
                { key: "dictionaries", text: qsTr("Dictionaries"), icon: "dictionary", pageIndex: 4, sub: true },
                { key: "audio", text: qsTr("Audio sources"), icon: "volume-on", pageIndex: 5, sub: true }
            ] },
            { title: qsTr("Learning"), pages: [
                { key: "anki", text: qsTr("Anki cards"), icon: "anki", pageIndex: 6 },
                { key: "manga", text: qsTr("Manga"), icon: "note-stack", pageIndex: 7 },
                { key: "tracking", text: qsTr("Tracking"), icon: "list", pageIndex: 8 }
            ] },
            { title: qsTr("App"), pages: [
                { key: "keys", text: qsTr("Keys"), icon: "keyboard", pageIndex: 9 },
                { key: "controller", text: qsTr("Controller"), icon: "gear", pageIndex: 10, sub: true },
                { key: "app", text: qsTr("Language & updates"), icon: "kana", pageIndex: 11 }
            ] }
        ]

        function indexOf(key) {
            for (const g of settings.groups) {
                for (const p of g.pages) {
                    if (p.key === key) {
                        return p.pageIndex;
                    }
                }
            }
            return 0;
        }

        function titleOf(index) {
            for (const g of settings.groups) {
                for (const p of g.pages) {
                    if (p.pageIndex === index) {
                        return p.text;
                    }
                }
            }
            return "";
        }

        property int currentPage: 0
        onCurrentPageChanged: {
            if (root.opened) {
                settings.pageShown();
            }
        }

        /* Let the open page refresh what it shows (connection checks...) */
        function pageShown() {
            const page = stack.children[settings.currentPage];
            if (page && typeof page.pageShown === "function") {
                page.pageShown();
            }
        }
        readonly property bool searching: searchField.text.trim().length > 0

        /* Search: how many texts on each page contain the query */
        property var hits: ({})

        function textOf(item) {
            if (item instanceof TextInput || item instanceof TextEdit) {
                return "";
            }
            let t = "";
            if (typeof item.text === "string") {
                t += item.text + "\n";
            }
            if (typeof item.title === "string") {
                t += item.title;
            }
            return t.toLowerCase();
        }

        function countMatches(item, query) {
            if (!item) {
                return 0;
            }
            let n = textOf(item).indexOf(query) >= 0 ? 1 : 0;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; ++i) {
                n += countMatches(kids[i], query);
            }
            return n;
        }

        /* First visible item on a page whose text matches */
        function firstMatch(item, query) {
            if (!item || !item.visible) {
                return null;
            }
            if (textOf(item).indexOf(query) >= 0) {
                return item;
            }
            const kids = item.children || [];
            for (let i = 0; i < kids.length; ++i) {
                const m = firstMatch(kids[i], query);
                if (m) {
                    return m;
                }
            }
            return null;
        }

        /* Every SettingsBox under item */
        function boxesIn(item, out) {
            if (!item) {
                return out;
            }
            if (item.hasOwnProperty("searchHidden") && item.hasOwnProperty("crumb")) {
                out.push(item);
                return out;
            }
            const kids = item.children || [];
            for (let i = 0; i < kids.length; ++i) {
                boxesIn(kids[i], out);
            }
            return out;
        }

        function search(text) {
            const query = text.trim().toLowerCase();
            const result = {};
            /* The start page repeats other pages' switches: not searched */
            for (let i = 1; i < stack.children.length; ++i) {
                const page = stack.children[i];
                if (page.hasOwnProperty("searching")) {
                    page.searching = query.length > 0;
                }
                const boxes = settings.boxesIn(page, []);
                if (boxes.length === 0) {
                    result[i] = query.length > 0 ? countMatches(page, query) : 0;
                    continue;
                }
                let hits = 0;
                for (const box of boxes) {
                    const match = query.length > 0 && countMatches(box, query) > 0;
                    box.searchHidden = query.length > 0 && !match;
                    box.showCrumb = query.length > 0;
                    if (box.crumb.length === 0) {
                        box.crumb = settings.titleOf(i);
                    }
                    hits += match ? 1 : 0;
                }
                result[i] = hits;
            }
            settings.hits = result;
            /* Open the first page with a hit */
            if (query.length > 0 && !(result[settings.currentPage] > 0)) {
                let found = false;
                for (const g of settings.groups) {
                    for (const p of g.pages) {
                        if (!found && result[p.pageIndex] > 0) {
                            settings.currentPage = p.pageIndex;
                            found = true;
                        }
                    }
                }
            }
            Qt.callLater(settings.scrollToMatch);
        }

        /* Scroll the open page so the first match is in view */
        function scrollToMatch() {
            const query = searchField.text.trim().toLowerCase();
            if (query.length === 0) {
                return;
            }
            const target = firstMatch(stack.children[settings.currentPage], query);
            if (!target) {
                return;
            }
            let flick = target.parent;
            while (flick && !(flick instanceof Flickable)) {
                flick = flick.parent;
            }
            if (!flick) {
                return;
            }
            const pos = target.mapToItem(flick.contentItem, 0, 0);
            flick.contentY = Math.max(0, Math.min(pos.y - 60, flick.contentHeight - flick.height));
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            /* Menu */
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 250
                color: "#111113"

                ColumnLayout {
                    anchors {
                        fill: parent
                        margins: 14
                    }
                    spacing: 6

                    RowLayout {
                        spacing: 4
                        BackArrow {
                            tip: qsTr("Close settings (Esc)")
                            onClicked: root.close()
                        }
                        Label {
                            text: qsTr("Settings")
                            color: "#f2f2f2"
                            font.pixelSize: 22
                            font.bold: true
                        }
                    }

                    TextField {
                        id: searchField
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        Layout.bottomMargin: 6
                        placeholderText: qsTr("Search settings")
                        color: "#eeeeee"
                        placeholderTextColor: "#77777d"
                        leftPadding: 32
                        background: Rectangle {
                            radius: 8
                            color: "#1c1c20"
                            border.color: searchField.activeFocus ? "#8a8a90" : "#2a2a2f"
                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 10
                                width: 14
                                height: 14
                                source: Utils.toImageProvider("search", Qt.color("#8a8a90"))
                                sourceSize.width: 28
                                sourceSize.height: 28
                            }
                        }
                        onTextChanged: settings.search(text)
                        Keys.onEscapePressed: {
                            if (searchField.text.length > 0) {
                                searchField.text = "";
                            } else {
                                root.close();
                            }
                        }
                    }

                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentHeight: menuColumn.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: menuColumn
                            width: parent.width
                            spacing: 2

                            Repeater {
                                model: settings.groups
                                delegate: Column {
                                    id: group
                                    required property var modelData
                                    width: menuColumn.width
                                    spacing: 2
                                    visible: !settings.searching ||
                                             group.modelData.pages.some(p => (settings.hits[p.pageIndex] ?? 0) > 0)

                                    Label {
                                        visible: group.modelData.title.length > 0
                                        topPadding: 12
                                        bottomPadding: 4
                                        leftPadding: 10
                                        text: group.modelData.title.toUpperCase()
                                        color: "#6e6e74"
                                        font.pixelSize: 11
                                        font.bold: true
                                        font.letterSpacing: 1
                                    }

                                    Repeater {
                                        model: group.modelData.pages
                                        delegate: Rectangle {
                                            id: entry
                                            required property var modelData
                                            readonly property bool current: settings.currentPage === entry.modelData.pageIndex
                                            readonly property int hitCount: settings.hits[entry.modelData.pageIndex] ?? 0
                                            signal clicked()
                                            visible: !settings.searching || entry.hitCount > 0
                                            width: menuColumn.width
                                            height: entry.modelData.sub ? 32 : 36
                                            radius: 8
                                            color: entry.current ? "#26262b" : entryArea.containsMouse ? "#1d1d21" : "transparent"
                                            onClicked: {
                                                settings.currentPage = entry.modelData.pageIndex;
                                                Qt.callLater(settings.scrollToMatch);
                                            }

                                            /* Red marker on the open page */
                                            Rectangle {
                                                visible: entry.current
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 3
                                                height: 18
                                                radius: 1.5
                                                color: root.red
                                            }
                                            Image {
                                                id: entryIcon
                                                anchors.verticalCenter: parent.verticalCenter
                                                x: entry.modelData.sub ? 34 : 14
                                                width: 16
                                                height: 16
                                                source: Utils.toImageProvider(entry.modelData.icon, Qt.color(entry.current ? "#ffffff" : "#a8a8ae"))
                                                sourceSize.width: 32
                                                sourceSize.height: 32
                                            }
                                            Label {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.left: entryIcon.right
                                                anchors.leftMargin: 12
                                                text: entry.modelData.text
                                                color: entry.current ? "#ffffff" : "#c8c8cc"
                                                font.pixelSize: 14
                                                font.bold: entry.current
                                            }
                                            Label {
                                                visible: settings.searching
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.right: parent.right
                                                anchors.rightMargin: 10
                                                text: entry.hitCount
                                                color: "#8a8a90"
                                                font.pixelSize: 11
                                            }
                                            MouseArea {
                                                id: entryArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: entry.clicked()
                                            }
                                        }
                                    }
                                }
                            }

                            Label {
                                visible: settings.searching &&
                                         !Object.keys(settings.hits).some(k => settings.hits[k] > 0)
                                topPadding: 12
                                leftPadding: 10
                                text: qsTr("Nothing found")
                                color: "#8a8a90"
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillHeight: true
                width: 1
                color: "#222226"
            }

            StackLayout {
                id: stack
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: settings.currentPage

                HomePage {
                    onOpenSection: key => settings.currentPage = settings.indexOf(key)
                }

                PlayerSection { }

                SubtitlesSection {
                    previewFrame: root.frame
                }

                LookupsSection { }

                DictionaryPage { }

                AudioSourcesPage { }

                AnkiIntegrationPage { }

                MangaSection { }

                TrackingSection { }

                KeybindsPage { }

                ControllerPage { }

                AppSection { }
            }
        }

        /* "Saved · Undo" after a setting changes */
        Connections {
            target: MementoSettings
            enabled: root.opened
            function onSettingChanged(name) {
                toastText.text = qsTr("Saved");
                undoLink.visible = true;
                toast.visible = true;
                toastTimer.restart();
            }
        }

        Timer {
            id: toastTimer
            interval: 4000
            onTriggered: toast.visible = false
        }

        Rectangle {
            id: toast
            visible: false
            anchors {
                horizontalCenter: parent.horizontalCenter
                horizontalCenterOffset: 125
                bottom: parent.bottom
                bottomMargin: 24
            }
            width: toastRow.implicitWidth + 32
            height: 40
            radius: 20
            color: "#2a2a30"
            border.color: "#3a3a40"

            Row {
                id: toastRow
                anchors.centerIn: parent
                spacing: 12
                Text {
                    id: toastText
                    anchors.verticalCenter: parent.verticalCenter
                    color: "#f2f2f2"
                    font.pixelSize: 13
                }
                Text {
                    visible: undoLink.visible
                    anchors.verticalCenter: parent.verticalCenter
                    text: "·"
                    color: "#8a8a90"
                }
                LinkButton {
                    id: undoLink
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Undo")
                    color: "#ffffff"
                    font.bold: true
                    onClicked: {
                        if (MementoSettings.undoLast()) {
                            toastText.text = qsTr("Undone");
                        }
                        undoLink.visible = false;
                        toastTimer.restart();
                    }
                }
            }
        }

        /* The pages' bottom buttons: one white Apply, the rest as links */
        Component {
            id: footerButton
            AbstractButton {
                id: footerBtn
                readonly property bool main: footerBtn.DialogButtonBox.buttonRole === DialogButtonBox.ApplyRole
                implicitWidth: footerText.implicitWidth + (footerBtn.main ? 44 : 16)
                implicitHeight: 36
                hoverEnabled: true
                background: Rectangle {
                    radius: 9
                    color: footerBtn.main ? (footerBtn.hovered ? "#ffffff" : "#e6e6e6") : "transparent"
                }
                contentItem: Text {
                    id: footerText
                    text: footerBtn.text.replace("&", "")
                    color: footerBtn.main ? "#141414" : (footerBtn.hovered ? "#ffffff" : "#a8a8ae")
                    font.pixelSize: 14
                    font.bold: footerBtn.main
                    font.underline: !footerBtn.main && footerBtn.hovered
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        /* Give a page's DialogButtonBox the buttons above */
        function styleFooters(item) {
            if (!item) {
                return;
            }
            if (item instanceof DialogButtonBox) {
                const buttons = item.standardButtons;
                item.delegate = footerButton;
                /* Help and the reset links first, Apply last */
                item.buttonLayout = DialogButtonBox.KdeLayout;
                item.alignment = Qt.AlignRight | Qt.AlignVCenter;
                item.spacing = 6;
                item.padding = 12;
                if (item.background) {
                    item.background.visible = false;
                }
                /* Rebuild the buttons with the new look */
                item.standardButtons = DialogButtonBox.NoButton;
                item.standardButtons = buttons;
                return;
            }
            const kids = item.children || [];
            for (let i = 0; i < kids.length; ++i) {
                styleFooters(kids[i]);
            }
        }

        Component.onCompleted: {
            for (let i = 0; i < stack.children.length; ++i) {
                const page = stack.children[i];
                if (page.footer) {
                    styleFooters(page.footer);
                }
                if (page.background) {
                    page.background.visible = false;
                }
            }
        }
    }
}
