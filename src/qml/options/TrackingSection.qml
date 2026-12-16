import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Ripose.Memento

/* Settings › Tracking. Manga time tracking is on the Manga page.
 * Built from the old option pages. Every change saves by itself (a moment
 * later), so there's no Apply. */
Page {
    id: root

    property int preferredWidth: 640
    property int groupSpacing: 10

    /* Set by the settings window while its search box has text */
    property bool searching: false

    /* Open tab (no tabs) */
    property int tab: 0
    readonly property var tabs: []

    /* Rarely used boxes stay folded until asked for */
    property bool showAdvanced: false
    readonly property int advancedCount: 0

    /* What "Restore defaults" on this page puts back */
    readonly property var settingNames: [

    ]


    background: null

    ScrollView {
        id: scrollView
        anchors.fill: parent
        contentWidth: availableWidth
        leftPadding: root.groupSpacing
        rightPadding: root.groupSpacing
        clip: true

        readonly property bool atBottom:
            (ScrollBar.vertical.position + ScrollBar.vertical.size) >= 0.99

        ColumnLayout {
            id: scrollViewLayout
            width: scrollView.availableWidth
            spacing: root.groupSpacing

            Item {
                implicitHeight: root.groupSpacing
            }

            SectionHeader {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Tracking")
                subtitle: qsTr("Logging what you watch to Toggl and MyAnimeList.")
                tabs: root.searching ? [] : root.tabs
                tab: root.tab
                onTabClicked: index => root.tab = index
            }

            SettingsBox {
                id: togglBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Toggl")

                crumb: qsTr("Tracking")
                property var workspaces: []
                property var projects: [{ name: "", label: "" }]
                property string listError: ""

                function loadLists() {
                    togglBox.listError = "";
                    TogglClient.loadWorkspaces();
                    TogglClient.loadProjects();
                }

                Component.onCompleted: {
                    if (TogglClient.hasToken()) {
                        togglBox.loadLists();
                    }
                }

                Connections {
                    target: TogglClient
                    function onWorkspacesLoaded(success, workspaces, error) {
                        if (!success) {
                            togglBox.listError = error;
                            return;
                        }
                        const list = [{ id: 0, name: qsTr("(default workspace)") }].concat(workspaces);
                        togglBox.workspaces = list;
                        workspaceBox.currentIndex = Math.max(0, list.findIndex(w => w.id === TogglClient.workspaceId));
                    }
                    function onProjectsLoaded(success, projects, error) {
                        if (!success) {
                            togglBox.listError = error;
                            return;
                        }
                        let list = [{ id: 0, name: "" }].concat(projects);
                        /* Keep a saved project that isn't in the list (archived, renamed) */
                        if (TogglClient.project.length > 0 &&
                                !list.some(p => p.name.toLowerCase() === TogglClient.project.toLowerCase())) {
                            list.push({ id: -1, name: TogglClient.project });
                        }
                        togglBox.projects = list;
                        projectBox.currentIndex = Math.max(0, list.findIndex(
                            p => p.name.toLowerCase() === TogglClient.project.toLowerCase()));
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Ask to log finished episodes to Toggl")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: TogglClient.enabled
                            onClicked: TogglClient.enabled = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Episode end fallback (% of length, when there is no ending chapter or subtitle file)")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 50
                            to: 100
                            value: TogglClient.endFallbackPercent
                            onValueModified: TogglClient.endFallbackPercent = value
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Also ask when leaving or closing a file after (% watched)")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 10
                            to: 100
                            value: TogglClient.lateAskPercent
                            onValueModified: TogglClient.lateAskPercent = value
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Log time actually played (no pauses or skips) instead of the full length")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: TogglClient.usePlayedTime
                            onClicked: TogglClient.usePlayedTime = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("API token (toggl.com → Profile settings → API Token)")
                        }
                        TextField {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 260
                            echoMode: TextInput.Password
                            placeholderText: TogglClient.hasToken() ? qsTr("saved (type to replace)") : qsTr("paste your token")
                            onEditingFinished: {
                                if (text.length > 0) {
                                    TogglClient.setToken(text);
                                    text = "";
                                    togglBox.loadLists();
                                }
                            }
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Workspace")
                        }
                        ComboBox {
                            id: workspaceBox
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 260
                            textRole: "name"
                            valueRole: "id"
                            model: togglBox.workspaces
                            onActivated: {
                                TogglClient.workspaceId = currentValue;
                                TogglClient.loadProjects();
                            }
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Project")
                        }
                        ComboBox {
                            id: projectBox
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 260
                            textRole: "name"
                            valueRole: "name"
                            model: togglBox.projects
                            displayText: currentText.length > 0 ? currentText : qsTr("(no project)")
                            delegate: ItemDelegate {
                                required property var modelData
                                width: projectBox.width
                                text: modelData.name.length > 0 ? modelData.name : qsTr("(no project)")
                            }
                            onActivated: TogglClient.project = currentValue
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Description ({show} and {episode} are filled in)")
                        }
                        TextField {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 260
                            placeholderText: "{show} E{episode}"
                            text: TogglClient.description
                            onEditingFinished: TogglClient.description = text
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Tags (comma separated, optional)")
                        }
                        TextField {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 260
                            text: TogglClient.tags
                            onEditingFinished: TogglClient.tags = text
                        }
                    }



                    Label {
                        Layout.fillWidth: true
                        wrapMode: Label.WordWrap
                        color: togglBox.listError.length > 0 ? "#e06c6c" : MementoPalette.placeholderText
                        text: [
                            togglBox.listError,
                            qsTr("Example: %1").arg(TogglClient.describe("Frieren", "12")),
                            TogglClient.pendingCount > 0 ?
                                qsTr("%1 entry(s) waiting to be sent.").arg(TogglClient.pendingCount) : ""
                        ].filter(x => x.length > 0).join("\n")
                    }
                }
            }

            SettingsBox {
                id: malBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("MyAnimeList")

                crumb: qsTr("Tracking")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Offer to update MyAnimeList when an episode ends")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MalClient.enabled
                            onClicked: MalClient.enabled = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Client ID")
                        }
                        TextField {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 300
                            placeholderText: qsTr("from myanimelist.net/apiconfig")
                            text: MalClient.clientId
                            onEditingFinished: MalClient.clientId = text
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        wrapMode: Label.WordWrap
                        textFormat: Text.StyledText
                        linkColor: "#6ea8fe"
                        text: qsTr("<a href=\"https://myanimelist.net/apiconfig\">How to get a client ID</a>: on that page click Create ID, App Type <b>other</b>, App Redirect URL <b>%1</b>, fill in the rest, submit, then copy the Client ID here.").arg(MalClient.redirectUri)
                        onLinkActivated: link => MalClient.openUrl(link)
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: MalClient.loggedIn ?
                                      qsTr("Logged in as %1").arg(MalClient.userName.length > 0 ? MalClient.userName : "…") :
                                      qsTr("Not logged in")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            visible: !MalClient.loggedIn
                            enabled: MalClient.clientId.length > 0
                            text: qsTr("Log in…")
                            onClicked: MalClient.login()
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            visible: MalClient.loggedIn
                            text: qsTr("Log out")
                            onClicked: MalClient.logout()
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        wrapMode: Label.WordWrap
                        color: MementoPalette.placeholderText
                        text: [
                            MalClient.loginStatus,
                            MalClient.pendingCount > 0 ? qsTr("%1 update(s) waiting to be sent.").arg(MalClient.pendingCount) : ""
                        ].filter(x => x.length > 0).join("\n")
                    }
                }
            }

            /* Advanced boxes and Restore defaults */
            RowLayout {
                Layout.fillWidth: true
                Layout.maximumWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                visible: !root.searching

                LinkButton {
                    visible: root.advancedCount > 0
                    text: root.showAdvanced ?
                        qsTr("Hide advanced settings") :
                        qsTr("Show advanced settings (%1)").arg(root.advancedCount)
                    onClicked: root.showAdvanced = !root.showAdvanced
                }
                Item {
                    Layout.fillWidth: true
                }
                LinkButton {
                    visible: root.settingNames.length > 0
                    text: qsTr("Restore this page's defaults")
                    onClicked: {
                        for (const name of root.settingNames) {
                            MementoSettings.resetToDefault(name);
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
