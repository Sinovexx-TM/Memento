import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Ripose.Memento

/* Settings start page: whether everything Memento talks to is working
 * (each tile opens its page), the switches people flip most, and every
 * setting that's no longer at its default with its own Reset. */
Page {
    id: root

    property int preferredWidth: 760
    property int groupSpacing: 10

    /* Set by the settings window while its search box has text */
    property bool searching: false

    /* Open another settings page by its key */
    signal openSection(string key)

    /* Connection states: "ok", "warn", "bad", "off" or "" while checking */
    property string ankiState: ""
    property string ankiText: ""
    property string helperState: ""
    property string mokuroState: ""
    property string mokuroText: ""

    property var changed: []

    function refreshChanged() {
        root.changed = MementoSettings.changedFromDefault();
    }

    /* "searchPauseOnHover" -> "Pause on hover" */
    function label(name) {
        const known = {
            searchNetflixControls: qsTr("Netflix-style player controls"),
            searchEpisodeInfo: qsTr("Show and episode name with the controls"),
            searchCardBuilder: qsTr("Card builder before adding a card"),
            searchPauseOnHover: qsTr("Pause when hovering on subtitles"),
            searchResumeOnHoverExit: qsTr("Resume when the cursor leaves the subtitles"),
            searchSubtitleFurigana: qsTr("Furigana over subtitles"),
            searchHideMpvSubs: qsTr("Hide mpv subtitles under Memento's"),
            searchHideSubs: qsTr("Hide subtitles while playing"),
            behaviorSubtitlePause: qsTr("Pause at the end of each subtitle")
        };
        if (known[name]) {
            return known[name];
        }
        const rest = name.replace(/^(application|behavior|search|interface|ocr|subtitleList)/, "");
        const words = rest.replace(/([a-z0-9])([A-Z])/g, "$1 $2").toLowerCase();
        return words.charAt(0).toUpperCase() + words.slice(1);
    }

    /* Which page a setting lives on, for the list */
    function sectionOf(name) {
        if (name.startsWith("subtitleList") || name.startsWith("interfaceSubtitle") ||
                name.startsWith("behaviorSubtitle") || name.startsWith("behaviorSecondarySubtitle") || /^search(Hide|PauseOnHover|ResumeOnHover|SubtitleFurigana|ReplaceNewlines|NewlineReplacer|RemoveRegex)/.test(name)) {
            return qsTr("Subtitles");
        }
        if (name.startsWith("search") && !/^search(Netflix|EpisodeInfo|CardBuilder)/.test(name)) {
            return qsTr("Lookups");
        }
        if (name.startsWith("interface") && !name.startsWith("interfaceSystem")) {
            return qsTr("Lookups");
        }
        if (name === "searchCardBuilder") {
            return qsTr("Anki cards");
        }
        if (name.startsWith("application") || name.startsWith("ocr") || name.startsWith("interfaceSystem")) {
            return qsTr("Language & updates");
        }
        return qsTr("Player & controls");
    }

    function checkConnections() {
        if (AnkiConfig.enabled) {
            root.ankiState = "";
            AnkiClient.testConnection().then(function(result) {
                root.ankiState = result.success ? "ok" : "bad";
                root.ankiText = result.success ? qsTr("Connected") :
                    qsTr("Can't reach Anki. Is it open with AnkiConnect?");
            });
        } else {
            root.ankiState = "off";
            root.ankiText = qsTr("Turned off");
        }

        root.helperState = "";
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                root.helperState = xhr.status > 0 ? "ok" : "bad";
            }
        };
        xhr.open("GET", Features.helperUrl + "/");
        xhr.timeout = 3000;
        xhr.send();

        root.mokuroState = "";
        MangaLibrary.checkMokuro();
    }

    /* Called by the settings window each time this page is shown */
    function pageShown() {
        root.refreshChanged();
        root.checkConnections();
    }

    Connections {
        target: MementoSettings
        function onChangedFromDefaultChanged() {
            root.refreshChanged();
        }
    }

    Connections {
        target: MangaLibrary
        function onMokuroChecked(installed, detail) {
            root.mokuroState = installed ? "ok" : (MangaLibrary.root.length > 0 ? "warn" : "off");
            root.mokuroText = installed ? qsTr("Installed") :
                MangaLibrary.root.length > 0 ? qsTr("Not installed. Install it on the Manga page") :
                qsTr("Not set up (only needed for manga)");
        }
    }

    background: null

    /* One connection: a dot, the name, its state; click opens its page */
    component Tile: Rectangle {
        id: tile
        property string name
        property string level
        property string detail
        property string section
        Layout.fillWidth: true
        Layout.preferredHeight: 74
        radius: 12
        color: tileArea.containsMouse ? "#232328" : "#1c1c20"
        border.color: "#2a2a2f"

        Rectangle {
            id: dot
            x: 16
            y: 18
            width: 10
            height: 10
            radius: 5
            color: tile.level === "ok" ? "#46d369" :
                   tile.level === "warn" ? "#f5b742" :
                   tile.level === "bad" ? "#ff5a5f" :
                   tile.level === "off" ? "#55555a" : "transparent"
            border.color: tile.level === "" ? "#8a8a90" : "transparent"
        }
        Label {
            id: tileName
            anchors {
                left: dot.right
                leftMargin: 10
                right: parent.right
                rightMargin: 14
                verticalCenter: dot.verticalCenter
            }
            text: tile.name
            color: "#f2f2f2"
            font.pixelSize: 14
            font.bold: true
            elide: Text.ElideRight
        }
        Label {
            anchors {
                left: tileName.left
                right: parent.right
                rightMargin: 14
                top: tileName.bottom
                topMargin: 6
            }
            text: tile.level === "" ? qsTr("Checking…") : tile.detail
            color: tile.level === "bad" ? "#ff8a8c" : "#a8a8ae"
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openSection(tile.section)
        }
    }

    /* A switch on its own small card */
    component Quick: Rectangle {
        id: quick
        property string text
        property bool checked
        signal toggled(bool checked)
        Layout.fillWidth: true
        Layout.preferredHeight: 52
        radius: 12
        color: "#1c1c20"
        border.color: "#2a2a2f"
        Label {
            anchors {
                left: parent.left
                leftMargin: 16
                right: quickSwitch.left
                rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            text: quick.text
            color: "#e6e6e8"
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        SettingsSwitch {
            id: quickSwitch
            anchors {
                right: parent.right
                rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            checked: quick.checked
            onClicked: quick.toggled(checked)
        }
    }

    ScrollView {
        id: scrollView
        anchors.fill: parent
        contentWidth: availableWidth
        leftPadding: root.groupSpacing
        rightPadding: root.groupSpacing
        clip: true

        ColumnLayout {
            width: scrollView.availableWidth
            spacing: 14

            Item {
                implicitHeight: root.groupSpacing
            }

            SectionHeader {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Settings")
                subtitle: qsTr("Changes save as you make them.")
            }

            /* Connections */
            RowLayout {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Connections")
                    color: "#f2f2f2"
                    font.pixelSize: 15
                    font.bold: true
                }
                LinkButton {
                    text: qsTr("Check again")
                    onClicked: root.checkConnections()
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                columns: 3
                columnSpacing: 10
                rowSpacing: 10

                Tile {
                    name: qsTr("Anki")
                    level: root.ankiState
                    detail: root.ankiText
                    section: "anki"
                }
                Tile {
                    name: qsTr("Yomitan overlay")
                    level: !YomitanOverlay.available ? "off" :
                           !YomitanOverlay.enabled ? "off" :
                           YomitanOverlay.active ? "ok" : "bad"
                    detail: !YomitanOverlay.available ? qsTr("Not installed") :
                            !YomitanOverlay.enabled ? qsTr("Turned off") :
                            YomitanOverlay.active ? qsTr("Running") :
                            (YomitanOverlay.status.length > 0 ? YomitanOverlay.status : qsTr("Not running"))
                    section: "lookups"
                }
                Tile {
                    name: qsTr("Highlight helper")
                    level: root.helperState === "bad" ? "warn" : root.helperState
                    detail: root.helperState === "ok" ?
                        qsTr("Running: whole .mkv tracks, known %, highlighting") :
                        qsTr("Not running: known % and whole .mkv tracks are off")
                    section: "subtitles"
                }
                Tile {
                    name: qsTr("MyAnimeList")
                    level: MalClient.loggedIn ? "ok" : (MalClient.enabled ? "warn" : "off")
                    detail: MalClient.loggedIn ?
                        qsTr("Logged in as %1").arg(MalClient.userName) +
                            (MalClient.pendingCount > 0 ? qsTr(" · %1 waiting").arg(MalClient.pendingCount) : "") :
                        MalClient.enabled ? qsTr("Not logged in") : qsTr("Turned off")
                    section: "tracking"
                }
                Tile {
                    readonly property bool token: TogglClient.hasToken()
                    name: qsTr("Toggl")
                    level: !token ? "off" : TogglClient.pendingCount > 0 ? "warn" :
                           TogglClient.enabled ? "ok" : "off"
                    detail: !token ? qsTr("No API token") :
                            TogglClient.pendingCount > 0 ?
                                qsTr("%1 entry(s) waiting to be sent").arg(TogglClient.pendingCount) :
                            TogglClient.enabled ? qsTr("Logging episodes") : qsTr("Token saved, logging off")
                    section: "tracking"
                }
                Tile {
                    name: qsTr("mokuro (manga)")
                    level: root.mokuroState
                    detail: root.mokuroText
                    section: "manga"
                }
            }

            /* Quick switches */
            Label {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                text: qsTr("Quick switches")
                color: "#f2f2f2"
                font.pixelSize: 15
                font.bold: true
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                Quick {
                    text: qsTr("Netflix-style player controls")
                    checked: MementoSettings.searchNetflixControls
                    onToggled: c => MementoSettings.searchNetflixControls = c
                }
                Quick {
                    text: qsTr("Card builder before adding a card")
                    checked: MementoSettings.searchCardBuilder
                    onToggled: c => MementoSettings.searchCardBuilder = c
                }
                Quick {
                    id: reviewQuick
                    text: qsTr("Review cards later")
                    checked: {
                        const v = WatchHistory.option("review-later", true);
                        return v === true || v === "true";
                    }
                    onToggled: c => {
                        WatchHistory.setOption("review-later", c);
                        reviewQuick.checked = c;
                    }
                }
                Quick {
                    text: qsTr("Pause when hovering on subtitles")
                    checked: MementoSettings.searchPauseOnHover
                    onToggled: c => MementoSettings.searchPauseOnHover = c
                }
                Quick {
                    text: qsTr("Furigana over subtitles")
                    checked: MementoSettings.searchSubtitleFurigana
                    onToggled: c => MementoSettings.searchSubtitleFurigana = c
                }
                Quick {
                    text: qsTr("Hide mpv subtitles under Memento's")
                    checked: MementoSettings.searchHideMpvSubs
                    onToggled: c => MementoSettings.searchHideMpvSubs = c
                }
            }

            /* Changed from default */
            RowLayout {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Changed from default (%1)").arg(root.changed.length)
                    color: "#f2f2f2"
                    font.pixelSize: 15
                    font.bold: true
                }
                LinkButton {
                    visible: root.changed.length > 1
                    text: qsTr("Reset all")
                    onClicked: {
                        for (const name of root.changed) {
                            MementoSettings.resetToDefault(name);
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: changedColumn.implicitHeight + 12
                radius: 12
                color: "#1c1c20"
                border.color: "#2a2a2f"

                Column {
                    id: changedColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 6
                    }

                    Label {
                        visible: root.changed.length === 0
                        width: parent.width
                        padding: 12
                        text: qsTr("Everything is at its default.")
                        color: "#8a8a90"
                    }

                    Repeater {
                        model: root.changed
                        delegate: Rectangle {
                            id: changedRow
                            required property string modelData
                            width: changedColumn.width
                            height: 44
                            radius: 8
                            color: rowArea.containsMouse ? "#232328" : "transparent"

                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                            }
                            Label {
                                id: changedName
                                anchors {
                                    left: parent.left
                                    leftMargin: 12
                                    verticalCenter: parent.verticalCenter
                                }
                                width: parent.width * 0.5
                                text: root.label(changedRow.modelData)
                                color: "#e6e6e8"
                                elide: Text.ElideRight
                            }
                            Label {
                                anchors {
                                    left: changedName.right
                                    leftMargin: 8
                                    right: resetLink.left
                                    rightMargin: 12
                                    verticalCenter: parent.verticalCenter
                                }
                                text: root.sectionOf(changedRow.modelData) + " · " +
                                      MementoSettings.describeValue(changedRow.modelData)
                                color: "#8a8a90"
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            SettingsButton {
                                id: resetLink
                                kind: "outline"
                                anchors {
                                    right: parent.right
                                    rightMargin: 12
                                    verticalCenter: parent.verticalCenter
                                }
                                text: qsTr("Reset")
                                onClicked: MementoSettings.resetToDefault(changedRow.modelData)
                            }
                        }
                    }
                }
            }

            Item {
                implicitHeight: root.groupSpacing * 2
            }
        }
    }
}
