import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Ripose.Memento

/* Settings › Player & controls.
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
    readonly property int advancedCount: 2

    /* What "Restore defaults" on this page puts back */
    readonly property var settingNames: [
        "behaviorAutoFit",
        "behaviorAutoFitPercent",
        "behaviorFileOpenCustom",
        "behaviorFileOpenDirectory",
        "behaviorOscDuration",
        "behaviorOscFadeDuration",
        "behaviorOscMinMove",
        "behaviorOscMpvCursor",
        "behaviorOscPreviewThumbnails",
        "searchEpisodeInfo",
        "searchNetflixControls"
    ]

    FolderDialog {
        id: customFolderDialog
        title: qsTr("Select Custom Open Folder")
        currentFolder: MementoSettings.behaviorFileOpenCustom
        onAccepted: MementoSettings.behaviorFileOpenCustom = selectedFolder
    }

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
                title: qsTr("Player & controls")
                subtitle: qsTr("How the video fits, the control bar and the arrow keys.")
                tabs: root.searching ? [] : root.tabs
                tab: root.tab
                onTabClicked: index => root.tab = index
            }

            SettingsBox {
                id: playerBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Window")

                crumb: qsTr("Player & controls")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Auto fit media on load")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.behaviorAutoFit
                            onClicked: MementoSettings.behaviorAutoFit = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Auto fit media percentage")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 1
                            to: 1000
                            value: MementoSettings.behaviorAutoFitPercent
                            onValueModified: MementoSettings.behaviorAutoFitPercent = value
                        }
                    }
                }
            }

            SettingsBox {
                id: controlsBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Control bar")
                crumb: qsTr("Player & controls")

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            text: qsTr("Use the Netflix-style player controls")
                            wrapMode: Text.Wrap
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchNetflixControls
                            onClicked: MementoSettings.searchNetflixControls = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            text: qsTr("Show the show and episode name with the controls, and when paused")
                            wrapMode: Text.Wrap
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchEpisodeInfo
                            onClicked: MementoSettings.searchEpisodeInfo = checked
                        }
                    }
                }
            }

            SettingsBox {
                id: arrowBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Arrow keys")

                crumb: qsTr("Player & controls")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("← and → keys")
                        }
                        ComboBox {
                            id: arrowMode
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 260
                            textRole: "text"
                            valueRole: "value"
                            model: [
                                { text: qsTr("Go back/forward a few seconds"), value: "seconds" },
                                { text: qsTr("Previous/next subtitle line"), value: "lines" }
                            ]
                            Component.onCompleted: currentIndex = indexOfValue(WatchHistory.option("arrow-mode", "seconds"))
                            onActivated: WatchHistory.setOption("arrow-mode", currentValue)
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
                            text: qsTr("Seconds per key press")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            enabled: arrowMode.currentValue === "seconds"
                            editable: true
                            from: 1
                            to: 60
                            value: Number(WatchHistory.option("arrow-seconds", 5))
                            onValueModified: WatchHistory.setOption("arrow-seconds", value)
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        wrapMode: Label.WordWrap
                        color: MementoPalette.placeholderText
                        text: qsTr("The 10 s buttons on the control bar always jump 10 seconds.")
                    }
                }
            }

            SettingsBox {
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("File names")

                crumb: qsTr("Player & controls")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Show the file name on the pause screen")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: String(WatchHistory.option("pause-file-name", false)) === "true"
                            onClicked: WatchHistory.setOption("pause-file-name", checked)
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
                            text: qsTr("Show the folder name on Library series pages")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: String(WatchHistory.option("series-folder-name", true)) === "true"
                            onClicked: WatchHistory.setOption("series-folder-name", checked)
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        wrapMode: Label.WordWrap
                        color: MementoPalette.placeholderText
                        text: qsTr("When the pause screen hides it, hover the title to see the file name.")
                    }
                }
            }

            SettingsBox {
                id: oscBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Control bar timing")

                crumb: qsTr("Player & controls")
                shown: (root.searching || root.showAdvanced)
                readonly property bool advanced: true
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Visibility duration milliseconds")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 50
                            to: 9999
                            value: MementoSettings.behaviorOscDuration
                            onValueModified: MementoSettings.behaviorOscDuration = value
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Fade duration milliseconds")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 0
                            to: 9999
                            value: MementoSettings.behaviorOscFadeDuration
                            onValueModified: MementoSettings.behaviorOscFadeDuration = value
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Minimum mouse pixel movement")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 0
                            to: 99
                            value: MementoSettings.behaviorOscMinMove
                            onValueModified: MementoSettings.behaviorOscMinMove = value
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Allow mpv to control cursor visibility")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.behaviorOscMpvCursor
                            onClicked: MementoSettings.behaviorOscMpvCursor = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Show preview thumbnails")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.behaviorOscPreviewThumbnails
                            onClicked: MementoSettings.behaviorOscPreviewThumbnails = checked
                        }
                    }
                }
            }

            SettingsBox {
                id: openFileDirectoryBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Where Open file starts")

                crumb: qsTr("Player & controls")
                shown: (root.searching || root.showAdvanced)
                readonly property bool advanced: true
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Open file starting location")
                        }
                        ComboBox {
                            Layout.alignment: Qt.AlignRight
                            implicitContentWidthPolicy: ComboBox.WidestText
                            model: ListModel {
                                ListElement {
                                    text: qsTr("Current")
                                    value: MementoSetting.DirectoryCurrent
                                }
                                ListElement {
                                    text: qsTr("Custom")
                                    value: MementoSetting.DirectoryCustom
                                }
                                ListElement {
                                    text: qsTr("Documents")
                                    value: MementoSetting.DirectoryDocuments
                                }
                                ListElement {
                                    text: qsTr("Home")
                                    value: MementoSetting.DirectoryHome
                                }
                                ListElement {
                                    text: qsTr("Movies")
                                    value: MementoSetting.DirectoryMovies
                                }
                            }
                            textRole: "text"
                            valueRole: "value"
                            currentValue: MementoSettings.behaviorFileOpenDirectory
                            onActivated: MementoSettings.behaviorFileOpenDirectory = currentValue
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Custom file directory")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: qsTr("Browse")
                            onClicked: customFolderDialog.open()
                        }
                    }
                    Label {
                        Layout.alignment: Qt.AlignRight
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: MementoSettings.behaviorFileOpenCustom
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
