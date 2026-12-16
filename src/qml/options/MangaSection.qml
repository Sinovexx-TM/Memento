import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Ripose.Memento

/* Settings › Manga. Everything that was in the Manga page's own settings
 * dialog, plus the manga rows that were in Toggl and the manga folder.
 * Every change saves by itself. */
Page {
    id: root

    property int preferredWidth: 640
    property int groupSpacing: 10

    /* Set by the settings window while its search box has text */
    property bool searching: false

    /* mokuro: checked when the page is first shown and on "Check again" */
    property bool mokuroChecking: false
    property bool mokuroChecked: false
    property bool mokuroInstalled: false
    property string mokuroStatus: ""

    property var projects: [{ name: "" }]
    property string projectError: ""

    function checkMokuro() {
        root.mokuroChecking = true;
        MangaLibrary.checkMokuro();
    }

    function optionOn(name) {
        const v = WatchHistory.option(name, false);
        return v === true || v === "true";
    }

    /* Called by the settings window each time this page is shown */
    function pageShown() {
        if (!root.mokuroChecked && !root.mokuroChecking) {
            root.checkMokuro();
        }
        if (TogglClient.hasToken() && root.projects.length < 2) {
            root.projectError = "";
            TogglClient.loadProjects();
        }
    }

    Connections {
        target: MangaLibrary
        function onMokuroChecked(installed, detail) {
            root.mokuroChecking = false;
            root.mokuroChecked = true;
            root.mokuroInstalled = installed;
            root.mokuroStatus = installed ? detail :
                qsTr("mokuro isn't installed for this Python. %1").arg(detail);
        }
        function onInstallFinished(success, error) {
            root.mokuroStatus = success ? qsTr("mokuro installed.") : error;
            if (success) {
                root.mokuroInstalled = true;
            }
        }
    }

    Connections {
        target: TogglClient
        function onProjectsLoaded(success, projects, error) {
            if (!success) {
                root.projectError = error;
                return;
            }
            const saved = String(WatchHistory.option("manga-toggl-project", ""));
            let list = [{ name: "" }].concat(projects);
            /* Keep a saved project that isn't in the list (archived, renamed) */
            if (saved.length > 0 &&
                    !list.some(p => p.name.toLowerCase() === saved.toLowerCase())) {
                list.push({ name: saved });
            }
            root.projects = list;
        }
    }

    FolderDialog {
        id: folderDialog
        title: qsTr("Manga folder (one folder per series)")
        currentFolder: MangaLibrary.root.length > 0 ? "file:///" + MangaLibrary.root : ""
        onAccepted: MangaLibrary.root = MangaLibrary.localPath(folderDialog.selectedFolder)
    }

    background: null

    /* A row's text: the setting, and a grey line under it */
    component RowText: ColumnLayout {
        property alias text: main.text
        property alias detail: sub.text
        Layout.fillWidth: true
        spacing: 1
        Label {
            id: main
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }
        Label {
            id: sub
            Layout.fillWidth: true
            visible: sub.text.length > 0
            color: "#8a8a90"
            font.pixelSize: 11
            wrapMode: Text.Wrap
            elide: Text.ElideMiddle
            maximumLineCount: 3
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
            spacing: root.groupSpacing

            Item {
                implicitHeight: root.groupSpacing
            }

            SectionHeader {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Manga")
                subtitle: qsTr("Reading manga with mokuro: setup, reading and time tracking.")
            }

            SettingsBox {
                id: mokuroBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Text recognition (mokuro)")
                crumb: qsTr("Manga")

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        spacing: 12
                        RowText {
                            text: qsTr("Python")
                            detail: qsTr("mokuro reads the text in the pages; Memento starts it for you. Each volume takes a few minutes (much longer without a graphics card).")
                        }
                        TextField {
                            id: pythonField
                            Layout.preferredWidth: 200
                            placeholderText: "python"
                            text: MangaLibrary.python
                            onEditingFinished: {
                                if (MangaLibrary.python !== text) {
                                    MangaLibrary.python = text;
                                    root.checkMokuro();
                                }
                            }
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        spacing: 12
                        RowText {
                            text: qsTr("mokuro")
                            detail: root.mokuroChecking ? "" : root.mokuroStatus
                        }
                        Label {
                            text: root.mokuroChecking ? qsTr("checking…") :
                                  !root.mokuroChecked ? "" :
                                  root.mokuroInstalled ? qsTr("installed ✓") : qsTr("not found")
                            color: root.mokuroChecking ? "#8a8a90" :
                                   root.mokuroInstalled ? "#7fe39b" : "#ff8a8c"
                        }
                        SettingsButton {
                            kind: "primary"
                            visible: root.mokuroChecked && !root.mokuroChecking && !root.mokuroInstalled
                            enabled: !MangaLibrary.running
                            text: MangaLibrary.running && MangaLibrary.jobKind === "install" ?
                                qsTr("Installing…") : qsTr("Install")
                            onClicked: {
                                MangaLibrary.python = pythonField.text;
                                MangaLibrary.installMokuro();
                            }
                        }
                        LinkButton {
                            visible: !root.mokuroChecking
                            text: qsTr("Check again")
                            onClicked: {
                                MangaLibrary.python = pythonField.text;
                                root.checkMokuro();
                            }
                        }
                    }
                }
            }

            SettingsBox {
                id: readingBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Reading")
                crumb: qsTr("Manga")

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        spacing: 12
                        RowText {
                            text: qsTr("Manga folder")
                            detail: MangaLibrary.root.length > 0 ?
                                MangaLibrary.root : qsTr("Not chosen yet. One folder per series inside it.")
                        }
                        SettingsButton {
                            text: qsTr("Choose…")
                            onClicked: folderDialog.open()
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        RowText {
                            text: qsTr("Show two pages side by side")
                            detail: qsTr("D in the reader switches between one and two pages.")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: root.optionOn("manga-double")
                            onClicked: WatchHistory.setOption("manga-double", checked)
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        spacing: 12
                        RowText {
                            text: qsTr("Reading sessions")
                            detail: MangaLibrary.sessionsPath
                        }
                        LinkButton {
                            text: qsTr("Open folder")
                            onClicked: {
                                const p = String(MangaLibrary.sessionsPath).replace(/\\/g, "/");
                                Qt.openUrlExternally("file:///" + p.substring(0, p.lastIndexOf("/")));
                            }
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    /* Reader keys */
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 14
                        rowSpacing: 6

                        Repeater {
                            model: [
                                ["←", qsTr("next page (or click the black edge on the left)")],
                                ["→", qsTr("back (or click the black edge on the right)")],
                                ["D", qsTr("one / two pages")],
                                [qsTr("wheel"), qsTr("zoom (or click the page); drag to move")],
                                ["Esc", qsTr("back to the library")]
                            ]
                            delegate: RowLayout {
                                id: keyRow
                                required property var modelData
                                Layout.columnSpan: 2
                                Layout.fillWidth: true
                                spacing: 12
                                Rectangle {
                                    Layout.preferredWidth: Math.max(30, keyText.implicitWidth + 14)
                                    Layout.preferredHeight: 20
                                    radius: 4
                                    color: "#2a2a30"
                                    Text {
                                        id: keyText
                                        anchors.centerIn: parent
                                        text: keyRow.modelData[0]
                                        color: "#eeeeee"
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: keyRow.modelData[1]
                                    color: "#a8a8ae"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            SettingsBox {
                id: mangaTogglBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Time tracking")
                crumb: qsTr("Manga")

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        spacing: 12
                        RowText {
                            text: qsTr("Toggl description")
                            detail: qsTr("{show} and {volume} are filled in")
                        }
                        TextField {
                            Layout.preferredWidth: 260
                            placeholderText: "{show} {volume}"
                            text: String(WatchHistory.option("manga-toggl-description", "{show} {volume}"))
                            onEditingFinished: WatchHistory.setOption("manga-toggl-description",
                                                                      text.length > 0 ? text : "{show} {volume}")
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        spacing: 12
                        RowText {
                            text: qsTr("Toggl project")
                            detail: root.projectError
                        }
                        ComboBox {
                            id: mangaProjectBox
                            Layout.preferredWidth: 260
                            textRole: "name"
                            valueRole: "name"
                            model: root.projects
                            currentIndex: Math.max(0, root.projects.findIndex(
                                p => p.name.toLowerCase() === String(WatchHistory.option("manga-toggl-project", "")).toLowerCase()))
                            displayText: currentText.length > 0 ? currentText : qsTr("(no project)")
                            delegate: ItemDelegate {
                                required property var modelData
                                width: mangaProjectBox.width
                                text: modelData.name.length > 0 ? modelData.name : qsTr("(no project)")
                            }
                            onActivated: WatchHistory.setOption("manga-toggl-project", currentValue)
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: !TogglClient.hasToken()
                        text: qsTr("Add your Toggl API token under Tracking first.")
                        color: "#8a8a90"
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }
                }
            }

            Item {
                implicitHeight: root.groupSpacing * 2
            }
        }
    }
}
