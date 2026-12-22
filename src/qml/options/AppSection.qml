import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Ripose.Memento

/* Settings › Language & updates.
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
        "applicationAutoUpdateCheck",
        "applicationLanguage",
        "interfaceSystemIcons",
        "interfaceTheme",
        "ocrEnabled",
        "ocrModel",
        "ocrUseGpu"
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
                title: qsTr("Language & updates")
                subtitle: qsTr("Language, updates, the theme and text recognition.")
                tabs: root.searching ? [] : root.tabs
                tab: root.tab
                onTabClicked: index => root.tab = index
            }

            SettingsBox {
                id: languageBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Language")

                crumb: qsTr("Language & updates")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Interface language (Restart required)")
                        }
                        ComboBox {
                            Layout.alignment: Qt.AlignRight
                            implicitContentWidthPolicy: ComboBox.WidestText
                            model: ListModel {
                                ListElement {
                                    text: qsTr("System")
                                    value: MementoSetting.LanguageSystem
                                }
                                ListElement {
                                    text: "English"
                                    value: MementoSetting.LanguageEnglish
                                }
                                ListElement {
                                    text: "한국어 (MTL)"
                                    value: MementoSetting.LanguageKorean
                                }
                                ListElement {
                                    text: "简体中文 (MTL)"
                                    value: MementoSetting.LanguageChineseSimplified
                                }
                                ListElement {
                                    text: "繁體中文 (MTL)"
                                    value: MementoSetting.LanguageChineseTraditional
                                }
                            }
                            textRole: "text"
                            valueRole: "value"
                            currentValue: MementoSettings.applicationLanguage
                            onActivated: MementoSettings.applicationLanguage = currentValue
                        }
                    }
                }
            }

            SettingsBox {
                id: updateBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Update")

                crumb: qsTr("Language & updates")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Check for updates on launch")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.applicationAutoUpdateCheck
                            onClicked: MementoSettings.applicationAutoUpdateCheck = checked
                        }
                    }
                }
            }

            SettingsBox {
                id: themeBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Theme")

                crumb: qsTr("Language & updates")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        visible: !Features.isUnix
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Theme")
                        }
                        ComboBox {
                            Layout.alignment: Qt.AlignRight
                            implicitContentWidthPolicy: ComboBox.WidestText
                            /* Fork: no Light, this fork's pages are always dark */
                            model: ListModel {
                                ListElement {
                                    text: qsTr("System")
                                    value: MementoSetting.ThemeSystem
                                }
                                ListElement {
                                    text: qsTr("Dark")
                                    value: MementoSetting.ThemeDark
                                }
                            }
                            textRole: "text"
                            valueRole: "value"
                            currentValue: MementoSettings.interfaceTheme
                            onActivated: MementoSettings.interfaceTheme = currentValue
                        }
                    }

                    RowLayout {
                        visible: Features.isUnix
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Use system icons")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSystemIcons
                            onClicked: MementoSettings.interfaceSystemIcons = checked
                        }
                    }
                }
            }

            SettingsBox {
                id: ocrBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Text recognition (OCR)")

                crumb: qsTr("Language & updates")
                shown: (Features.ocr)
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Enabled")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.ocrEnabled
                            onClicked: MementoSettings.ocrEnabled = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Use GPU acceleration")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.ocrUseGpu
                            onClicked: MementoSettings.ocrUseGpu = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Use model")
                        }
                        TextField {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 250
                            placeholderText: qsTr("Hugging Face Model")
                            text: MementoSettings.ocrModel
                            onEditingFinished: MementoSettings.ocrModel = text
                        }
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
