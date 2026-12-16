import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Ripose.Memento

/* Settings › Lookups.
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
    readonly property int advancedCount: 3

    /* What "Restore defaults" on this page puts back */
    readonly property var settingNames: [
        "interfacePopupHeight",
        "interfacePopupWidth",
        "interfaceSearchConjFont",
        "interfaceSearchExpressionFont",
        "interfaceSearchGlossaryFont",
        "interfaceSearchKanjiFont",
        "interfaceSearchReadingFont",
        "interfaceSearchTagFont",
        "interfaceSearchWindow",
        "searchAutoPlayAudio",
        "searchDelay",
        "searchGlossaryStyle",
        "searchMatcherDeconj",
        "searchMatcherExact",
        "searchMatcherMecabIpadic",
        "searchMethod",
        "searchMiddleMouseScan",
        "searchModifier",
        "searchShowAnkiGlossaryCheckbox"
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
                title: qsTr("Lookups")
                subtitle: qsTr("Yomitan, how words are matched, and the popup.")
                tabs: root.searching ? [] : root.tabs
                tab: root.tab
                onTabClicked: index => root.tab = index
            }

            SettingsBox {
                id: yomitanBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Yomitan")

                crumb: qsTr("Lookups")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Look words up with the real Yomitan (Memento's own popup is only used when this is off or the overlay can't start)")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            enabled: YomitanOverlay.available
                            checked: YomitanOverlay.enabled
                            onClicked: YomitanOverlay.enabled = checked
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        wrapMode: Label.WordWrap
                        opacity: 0.75
                        text: qsTr("Status: %1").arg(YomitanOverlay.status)
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Yomitan's own settings: dictionaries, Anki card format, scanning, Backup (import your Chrome Yomitan's settings and dictionaries there)")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            enabled: YomitanOverlay.active
                            text: qsTr("Open")
                            onClicked: YomitanOverlay.openSettings()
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
                            text: qsTr("Show the overlay's text in red (to check it lines up with the subtitles)")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: YomitanOverlay.showText
                            onClicked: YomitanOverlay.showText = checked
                        }
                    }

                    RowLayout {
                        visible: YomitanOverlay.enabled && !YomitanOverlay.active && YomitanOverlay.available
                        Label {
                            Layout.fillWidth: true
                            wrapMode: Label.WordWrap
                            text: qsTr("The overlay isn't running.")
                        }
                        SettingsButton {
                            text: qsTr("Restart")
                            onClicked: YomitanOverlay.restart()
                        }
                    }
                }
            }

            SettingsBox {
                id: matcherBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Matcher")

                crumb: qsTr("Lookups")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Exact")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchMatcherExact
                            onClicked: MementoSettings.searchMatcherExact = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Deconjugation")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchMatcherDeconj
                            onClicked: MementoSettings.searchMatcherDeconj = checked
                        }
                    }






                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                        visible: Features.mecab
                    }

                    RowLayout {
                        visible: Features.mecab
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("MeCab IPAdic")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchMatcherMecabIpadic
                            onClicked: MementoSettings.searchMatcherMecabIpadic = checked
                        }
                    }
                }
            }

            SettingsBox {
                id: popupBehaviourBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Popup")

                crumb: qsTr("Lookups")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Search method")
                        }
                        ComboBox {
                            Layout.alignment: Qt.AlignRight
                            implicitContentWidthPolicy: ComboBox.WidestText
                            model: ListModel {
                                ListElement {
                                    text: qsTr("Hover")
                                    value: MementoSetting.SearchMethodHover
                                }
                                ListElement {
                                    text: qsTr("Modifier")
                                    value: MementoSetting.SearchMethodModifier
                                }
                            }
                            textRole: "text"
                            valueRole: "value"
                            currentValue: MementoSettings.searchMethod
                            onActivated: MementoSettings.searchMethod = currentValue
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Search hover millisecond delay")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 0
                            to: 99999
                            value: MementoSettings.searchDelay
                            onValueModified: MementoSettings.searchDelay = value
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Search modifier key")
                        }
                        ComboBox {
                            Layout.alignment: Qt.AlignRight
                            implicitContentWidthPolicy: ComboBox.WidestText
                            model: ListModel {
                                ListElement {
                                    text: qsTr("Alt")
                                    value: MementoSetting.ModifierAlt
                                }
                                ListElement {
                                    text: qsTr("Control")
                                    value: MementoSetting.ModifierControl
                                }
                                ListElement {
                                    text: qsTr("Shift")
                                    value: MementoSetting.ModifierShift
                                }
                                ListElement {
                                    text: qsTr("Super")
                                    value: MementoSetting.ModifierSuper
                                }
                            }
                            textRole: "text"
                            valueRole: "value"
                            currentValue: MementoSettings.searchModifier
                            onActivated: MementoSettings.searchModifier = currentValue
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Search using middle mouse button")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchMiddleMouseScan
                            onClicked: MementoSettings.searchMiddleMouseScan = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Glossary style")
                        }
                        ComboBox {
                            Layout.alignment: Qt.AlignRight
                            implicitContentWidthPolicy: ComboBox.WidestText
                            model: ListModel {
                                ListElement {
                                    text: qsTr("Bullet Points")
                                    value: MementoSetting.GlossaryStyleBullet
                                }
                                ListElement {
                                    text: qsTr("Line Breaks")
                                    value: MementoSetting.GlossaryStyleLineBreak
                                }
                                ListElement {
                                    text: qsTr("Pipes")
                                    value: MementoSetting.GlossaryStylePipe
                                }
                            }
                            textRole: "text"
                            valueRole: "value"
                            currentValue: MementoSettings.searchGlossaryStyle
                            onActivated: MementoSettings.searchGlossaryStyle = currentValue
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Auto play first result audio")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchAutoPlayAudio
                            onClicked: MementoSettings.searchAutoPlayAudio = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Show add to Anki glossary checkbox")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchShowAnkiGlossaryCheckbox
                            onClicked: MementoSettings.searchShowAnkiGlossaryCheckbox = checked
                        }
                    }
                }
            }

            SettingsBox {
                id: popupSizeBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Popup size")

                crumb: qsTr("Lookups")
                shown: (root.searching || root.showAdvanced)
                readonly property bool advanced: true
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Popup width")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 1
                            to: 99999
                            value: MementoSettings.interfacePopupWidth
                            onValueModified: MementoSettings.interfacePopupWidth = value
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Popup height")
                        }
                        SpinBox {
                            Layout.alignment: Qt.AlignRight
                            editable: true
                            from: 1
                            to: 99999
                            value: MementoSettings.interfacePopupHeight
                            onValueModified: MementoSettings.interfacePopupHeight = value
                        }
                    }
                }
            }

            SettingsBox {
                id: fontsBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Dictionary fonts")

                crumb: qsTr("Lookups")
                shown: (root.searching || root.showAdvanced)
                readonly property bool advanced: true
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Term Expression Font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSearchExpressionFont.family
                            onClicked: searchExpressionFontDialog.open()
                        }
                        FontDialog {
                            id: searchExpressionFontDialog
                            title: qsTr("Select Term Expression Font")
                            currentFont: MementoSettings.interfaceSearchExpressionFont
                            onAccepted: MementoSettings.interfaceSearchExpressionFont = selectedFont
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Bold")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchExpressionFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSearchExpressionFont;
                                f.bold = checked;
                                MementoSettings.interfaceSearchExpressionFont = f;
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
                            text: qsTr("Italics")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchExpressionFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSearchExpressionFont;
                                f.italic = checked;
                                MementoSettings.interfaceSearchExpressionFont = f;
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
                            text: qsTr("Term Reading Font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSearchReadingFont.family
                            onClicked: searchReadingFontDialog.open()
                        }
                        FontDialog {
                            id: searchReadingFontDialog
                            title: qsTr("Select Term Reading Font")
                            currentFont: MementoSettings.interfaceSearchReadingFont
                            onAccepted: MementoSettings.interfaceSearchReadingFont = selectedFont
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Bold")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchReadingFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSearchReadingFont;
                                f.bold = checked;
                                MementoSettings.interfaceSearchReadingFont = f;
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
                            text: qsTr("Italics")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchReadingFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSearchReadingFont;
                                f.italic = checked;
                                MementoSettings.interfaceSearchReadingFont = f;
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
                            text: qsTr("Term Conjugation Explanation Font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSearchConjFont.family
                            onClicked: searchConjFontDialog.open()
                        }
                        FontDialog {
                            id: searchConjFontDialog
                            title: qsTr("Select Term Conjugation Explanation Font")
                            currentFont: MementoSettings.interfaceSearchConjFont
                            onAccepted: MementoSettings.interfaceSearchConjFont = selectedFont
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Bold")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchConjFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSearchConjFont;
                                f.bold = checked;
                                MementoSettings.interfaceSearchConjFont = f;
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
                            text: qsTr("Italics")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchConjFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSearchConjFont;
                                f.italic = checked;
                                MementoSettings.interfaceSearchConjFont = f;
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
                            text: qsTr("Tag Font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSearchTagFont.family
                            onClicked: searchTagFontDialog.open()
                        }
                        FontDialog {
                            id: searchTagFontDialog
                            title: qsTr("Select Tag Font")
                            currentFont: MementoSettings.interfaceSearchTagFont
                            onAccepted: MementoSettings.interfaceSearchTagFont = selectedFont
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Bold")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchTagFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSearchTagFont;
                                f.bold = checked;
                                MementoSettings.interfaceSearchTagFont = f;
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
                            text: qsTr("Italics")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchTagFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSearchTagFont;
                                f.italic = checked;
                                MementoSettings.interfaceSearchTagFont = f;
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
                            text: qsTr("Glossary Font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSearchGlossaryFont.family
                            onClicked: searchGlossaryFontDialog.open()
                        }
                        FontDialog {
                            id: searchGlossaryFontDialog
                            title: qsTr("Select Glossary Font")
                            currentFont: MementoSettings.interfaceSearchGlossaryFont
                            onAccepted: MementoSettings.interfaceSearchGlossaryFont = selectedFont
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Bold")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchGlossaryFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSearchGlossaryFont;
                                f.bold = checked;
                                MementoSettings.interfaceSearchGlossaryFont = f;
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
                            text: qsTr("Italics")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchGlossaryFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSearchGlossaryFont;
                                f.italic = checked;
                                MementoSettings.interfaceSearchGlossaryFont = f;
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
                            text: qsTr("Kanji Font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSearchKanjiFont.family
                            onClicked: searchKanjiFontDialog.open()
                        }
                        FontDialog {
                            id: searchKanjiFontDialog
                            title: qsTr("Select Kanji Font")
                            currentFont: MementoSettings.interfaceSearchKanjiFont
                            onAccepted: MementoSettings.interfaceSearchKanjiFont = selectedFont
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Bold")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchKanjiFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSearchKanjiFont;
                                f.bold = checked;
                                MementoSettings.interfaceSearchKanjiFont = f;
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
                            text: qsTr("Italics")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchKanjiFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSearchKanjiFont;
                                f.italic = checked;
                                MementoSettings.interfaceSearchKanjiFont = f;
                            }
                        }
                    }
                }
            }

            SettingsBox {
                id: auxiliarySearchBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Auxiliary Search")

                crumb: qsTr("Lookups")
                shown: (root.searching || root.showAdvanced)
                readonly property bool advanced: true
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Open in a separate window")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchWindow
                            onClicked: MementoSettings.interfaceSearchWindow = checked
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
