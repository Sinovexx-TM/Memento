import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Ripose.Memento

/* Settings › Subtitles.
 * Built from the old option pages. Every change saves by itself (a moment
 * later), so there's no Apply. */
Page {
    id: root

    property int preferredWidth: 640
    property int groupSpacing: 10

    /* Set by the settings window while its search box has text */
    property bool searching: false

    /* Open tab (Look, Behaviour, Subtitle list) */
    property int tab: 0
    readonly property var tabs: [qsTr("Look"), qsTr("Behaviour"), qsTr("Subtitle list")]

    /* Rarely used boxes stay folded until asked for */
    property bool showAdvanced: false
    readonly property int advancedCount: 0

    /* What "Restore defaults" on this page puts back */
    readonly property var settingNames: [
        "behaviorSecondarySubtitleCursorShow",
        "behaviorSubtitleCursorShow",
        "behaviorSubtitlePause",
        "interfaceSubtitleBackground",
        "interfaceSubtitleColor",
        "interfaceSubtitleFont",
        "interfaceSubtitleFuriganaRatio",
        "interfaceSubtitleLineSpacing",
        "interfaceSubtitleListBackgroundColor",
        "interfaceSubtitleListHoverColor",
        "interfaceSubtitleListPrimaryFont",
        "interfaceSubtitleListSecondaryFont",
        "interfaceSubtitleListSelectedColor",
        "interfaceSubtitleListSelectedHoverColor",
        "interfaceSubtitleListTextColor",
        "interfaceSubtitleListTimestamps",
        "interfaceSubtitleListWindow",
        "interfaceSubtitleOffset",
        "interfaceSubtitleScale",
        "interfaceSubtitleStroke",
        "interfaceSubtitleStrokeColor",
        "searchHideMpvSubs",
        "searchHideSubs",
        "searchPauseOnHover",
        "searchRemoveRegex",
        "searchReplaceNewlines",
        "searchReplaceNewlinesWith",
        "searchResumeOnHoverExit",
        "searchSubtitleFurigana"
    ]

    property string previewFrame: ""

    component ValueSlider: RowLayout {
        id: valueSlider
        property string text: ""
        property string hint: ""
        property alias from: slider.from
        property alias to: slider.to
        /* Values are rounded to this (the slider itself has no steps, or
         * the Windows style draws a tick for every one) */
        property real stepSize: 0
        property real value: 0
        property string shown: ""
        signal moved(real value)
        spacing: 12

        ColumnLayout {
            Layout.preferredWidth: 190
            spacing: 0
            Label {
                text: valueSlider.text
            }
            Label {
                visible: valueSlider.hint.length > 0
                text: valueSlider.hint
                color: "#8a8a90"
                font.pixelSize: 11
            }
        }
        Slider {
            id: slider
            Layout.fillWidth: true
            value: valueSlider.value
            onMoved: {
                const step = valueSlider.stepSize;
                const v = step > 0 ? Math.round(slider.value / step) * step : slider.value;
                valueSlider.moved(Math.round(v * 10000) / 10000);
            }
        }
        Label {
            Layout.preferredWidth: 60
            horizontalAlignment: Text.AlignRight
            text: valueSlider.shown
            font.bold: true
        }
    }

    component Swatch: ColumnLayout {
        id: swatchItem
        property string text: ""
        property color swatch: "white"
        signal clicked()
        spacing: 3
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            width: 30
            height: 30
            radius: 15
            color: swatchItem.swatch
            border.color: swatchArea.containsMouse ? "#ffffff" : "#55555c"
            border.width: 2
            MouseArea {
                id: swatchArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: swatchItem.clicked()
            }
        }
        Label {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 70
            horizontalAlignment: Text.AlignHCenter
            text: swatchItem.text
            color: "#a8a8ae"
            font.pixelSize: 11
        }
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
                title: qsTr("Subtitles")
                subtitle: qsTr("How subtitles look, when they show, and the subtitle list.")
                tabs: root.searching ? [] : root.tabs
                tab: root.tab
                onTabClicked: index => root.tab = index
            }

            SettingsBox {
                id: subtitleBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Font, size and colours")

                crumb: qsTr("Subtitles › Look")
                shown: (root.searching || root.tab === 0)
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    /* Preview at the top, at the real proportions: a 16:9
                     * frame (a still of the video when one is open) with the
                     * subtitle sized and placed as in the player */
                    Rectangle {
                        id: preview
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(width * 9 / 16)
                        radius: 10
                        clip: true
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#3b4a5c" }
                            GradientStop { position: 1.0; color: "#151a22" }
                        }

                        /* How much smaller than the window the preview is */
                        readonly property real ratio: height / Math.max(1, root.Window.height > 0 ? root.Window.height : 800)

                        Image {
                            anchors.fill: parent
                            source: root.previewFrame
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: status === Image.Ready
                        }

                        StrokeLabel {
                            id: subtitleExampleLabel
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: preview.height * MementoSettings.interfaceSubtitleOffset

                            font.family: MementoSettings.interfaceSubtitleFont.family
                            font.bold: MementoSettings.interfaceSubtitleFont.bold
                            font.italic: MementoSettings.interfaceSubtitleFont.italic
                            font.underline: MementoSettings.interfaceSubtitleFont.underline
                            font.pixelSize: Math.max(4, preview.height * MementoSettings.interfaceSubtitleScale)
                            font.weight: MementoSettings.interfaceSubtitleFont.weight
                            font.overline: MementoSettings.interfaceSubtitleFont.overline
                            font.strikeout: MementoSettings.interfaceSubtitleFont.strikeout
                            font.letterSpacing: MementoSettings.interfaceSubtitleFont.letterSpacing
                            font.wordSpacing: MementoSettings.interfaceSubtitleFont.wordSpacing
                            font.kerning: MementoSettings.interfaceSubtitleFont.kerning
                            font.preferShaping: MementoSettings.interfaceSubtitleFont.preferShaping
                            font.hintingPreference: MementoSettings.interfaceSubtitleFont.hintingPreference
                            font.styleName: MementoSettings.interfaceSubtitleFont.styleName

                            color: MementoSettings.interfaceSubtitleColor
                            background: MementoSettings.interfaceSubtitleBackground
                            stroke: MementoSettings.interfaceSubtitleStrokeColor
                            strokeSize: MementoSettings.interfaceSubtitleStroke * preview.ratio
                            lineSpacing: MementoSettings.interfaceSubtitleLineSpacing * preview.ratio
                            text: "メメントを使って\nありがとうございます"
                        }

                        Label {
                            anchors {
                                left: parent.left
                                top: parent.top
                                margins: 10
                            }
                            text: qsTr("Preview")
                            color: "#ccffffff"
                            font.pixelSize: 11
                            background: Rectangle {
                                color: "#99000000"
                                radius: 4
                            }
                            leftPadding: 6
                            rightPadding: 6
                            topPadding: 2
                            bottomPadding: 2
                        }
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSubtitleFont.family
                            onClicked: subtitleFontDialog.open()
                        }
                        FontDialog {
                            id: subtitleFontDialog
                            title: qsTr("Select Subtitle Font")
                            currentFont: MementoSettings.interfaceSubtitleFont
                            onAccepted: MementoSettings.interfaceSubtitleFont = selectedFont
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
                            checked: MementoSettings.interfaceSubtitleFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSubtitleFont;
                                f.bold = checked;
                                MementoSettings.interfaceSubtitleFont = f;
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
                            checked: MementoSettings.interfaceSubtitleFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSubtitleFont;
                                f.italic = checked;
                                MementoSettings.interfaceSubtitleFont = f;
                            }
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    ValueSlider {
                        Layout.fillWidth: true
                        text: qsTr("Size")
                        hint: qsTr("share of the window height")
                        from: 0.01
                        to: Math.max(0.15, MementoSettings.interfaceSubtitleScale)
                        stepSize: 0.0025
                        value: MementoSettings.interfaceSubtitleScale
                        shown: (Math.round(value * 1000) / 10) + " %"
                        onMoved: v => MementoSettings.interfaceSubtitleScale = v
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    ValueSlider {
                        Layout.fillWidth: true
                        text: qsTr("Distance from the bottom")
                        hint: qsTr("share of the window height")
                        from: 0
                        to: Math.max(0.3, MementoSettings.interfaceSubtitleOffset)
                        stepSize: 0.0025
                        value: MementoSettings.interfaceSubtitleOffset
                        shown: (Math.round(value * 1000) / 10) + " %"
                        onMoved: v => MementoSettings.interfaceSubtitleOffset = v
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    ValueSlider {
                        Layout.fillWidth: true
                        text: qsTr("Line spacing")
                        from: Math.min(0, MementoSettings.interfaceSubtitleLineSpacing)
                        to: Math.max(40, MementoSettings.interfaceSubtitleLineSpacing)
                        stepSize: 1
                        value: MementoSettings.interfaceSubtitleLineSpacing
                        shown: Math.round(value) + " px"
                        onMoved: v => MementoSettings.interfaceSubtitleLineSpacing = v
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    ValueSlider {
                        Layout.fillWidth: true
                        text: qsTr("Outline")
                        from: 0
                        to: Math.max(30, MementoSettings.interfaceSubtitleStroke)
                        stepSize: 0.5
                        value: MementoSettings.interfaceSubtitleStroke
                        shown: (Math.round(value * 10) / 10) + " px"
                        onMoved: v => MementoSettings.interfaceSubtitleStroke = v
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                        visible: Features.mecab
                    }

                    ValueSlider {
                        Layout.fillWidth: true
                        visible: Features.mecab
                        text: qsTr("Furigana size")
                        hint: qsTr("compared with the subtitle")
                        from: Math.min(0.1, MementoSettings.interfaceSubtitleFuriganaRatio)
                        to: 1.0
                        stepSize: 0.05
                        value: MementoSettings.interfaceSubtitleFuriganaRatio
                        shown: Math.round(value * 100) + " %"
                        onMoved: v => MementoSettings.interfaceSubtitleFuriganaRatio = v
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    /* Colours as swatches in one row */
                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Colours")
                        }
                        Swatch {
                            text: qsTr("text")
                            swatch: MementoSettings.interfaceSubtitleColor
                            onClicked: textColorDialog.open()
                        }
                        Swatch {
                            text: qsTr("outline")
                            swatch: MementoSettings.interfaceSubtitleStrokeColor
                            onClicked: textStrokeDialog.open()
                        }
                        Swatch {
                            text: qsTr("background")
                            swatch: MementoSettings.interfaceSubtitleBackground
                            onClicked: textBackgroundDialog.open()
                        }
                        ColorDialog {
                            id: textColorDialog
                            title: qsTr("Select Subtitle Text Color")
                            options: ColorDialog.ShowAlphaChannel
                            selectedColor: MementoSettings.interfaceSubtitleColor
                            onAccepted: MementoSettings.interfaceSubtitleColor = selectedColor
                        }
                        ColorDialog {
                            id: textBackgroundDialog
                            title: qsTr("Select Subtitle Background Color")
                            options: ColorDialog.ShowAlphaChannel
                            selectedColor: MementoSettings.interfaceSubtitleBackground
                            onAccepted: MementoSettings.interfaceSubtitleBackground = selectedColor
                        }
                        ColorDialog {
                            id: textStrokeDialog
                            title: qsTr("Select Subtitle Stroke Color")
                            options: ColorDialog.ShowAlphaChannel
                            selectedColor: MementoSettings.interfaceSubtitleStrokeColor
                            onAccepted: MementoSettings.interfaceSubtitleStrokeColor = selectedColor
                        }
                    }
                }
            }

            SettingsBox {
                id: showingBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Showing and pausing")

                crumb: qsTr("Subtitles › Behaviour")
                shown: (root.searching || root.tab === 1)
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Automatically pause at the end of subtitles")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.behaviorSubtitlePause
                            onClicked: MementoSettings.behaviorSubtitlePause = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Show subtitles when the cursor is at the bottom of the player")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.behaviorSubtitleCursorShow
                            onClicked: MementoSettings.behaviorSubtitleCursorShow = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Show secondary subtitles when the cursor is at the top of the player")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.behaviorSecondarySubtitleCursorShow
                            onClicked: MementoSettings.behaviorSecondarySubtitleCursorShow = checked
                        }
                    }
                }
            }

            SettingsBox {
                id: jimakuBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Jimaku")

                crumb: qsTr("Subtitles › Behaviour")
                shown: (root.searching || root.tab === 1)
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            wrapMode: Label.WordWrap
                            text: qsTr("Download a Japanese subtitle when an episode has none")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: JimakuClient.enabled
                            onClicked: JimakuClient.enabled = checked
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
                            text: qsTr("API key (jimaku.cc → Account)")
                        }
                        TextField {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 260
                            echoMode: TextInput.Password
                            placeholderText: JimakuClient.hasToken() ? qsTr("saved (type to replace)") : qsTr("paste your key")
                            onEditingFinished: {
                                if (text.length > 0) {
                                    JimakuClient.setToken(text);
                                    text = "";
                                }
                            }
                        }
                    }
                }
            }

            SettingsBox {
                id: watchingBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("While watching")

                crumb: qsTr("Subtitles › Behaviour")
                shown: (root.searching || root.tab === 1)
                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Hide mpv subtitles while Memento subtitles are visible")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchHideMpvSubs
                            onClicked: MementoSettings.searchHideMpvSubs = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Hide Memento subtitles while playing media")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchHideSubs
                            onClicked: MementoSettings.searchHideSubs = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Pause when hovering on subtitles")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchPauseOnHover
                            onClicked: MementoSettings.searchPauseOnHover = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Resume when the cursor leaves the subtitles")
                            enabled: MementoSettings.searchPauseOnHover
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            enabled: MementoSettings.searchPauseOnHover
                            checked: MementoSettings.searchResumeOnHoverExit
                            onClicked: MementoSettings.searchResumeOnHoverExit = checked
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
                            text: qsTr("Show furigana over subtitles (inaccurate)")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchSubtitleFurigana
                            onClicked: MementoSettings.searchSubtitleFurigana = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Replace new lines in subtitles")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.searchReplaceNewlines
                            onClicked: MementoSettings.searchReplaceNewlines = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("New line replacement text")
                        }
                        TextField {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.searchReplaceNewlinesWith
                            onEditingFinished: MementoSettings.searchReplaceNewlinesWith = text
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Remove subtitle text matching regex")
                        }
                        TextField {
                            Layout.alignment: Qt.AlignRight
                            placeholderText: qsTr("Regex")
                            text: MementoSettings.searchRemoveRegex
                            onEditingFinished: MementoSettings.searchRemoveRegex = text
                        }
                    }
                }
            }

            SettingsBox {
                id: subtitleListBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Subtitle List")

                crumb: qsTr("Subtitles › Subtitle list")
                shown: (root.searching || root.tab === 2)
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
                            checked: MementoSettings.interfaceSubtitleListWindow
                            onClicked: MementoSettings.interfaceSubtitleListWindow = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Show timestamps")
                        }
                        SettingsSwitch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSubtitleListTimestamps
                            onClicked: MementoSettings.interfaceSubtitleListTimestamps = checked
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Primary subtitle font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSubtitleListPrimaryFont.family
                            onClicked: subtitleListPrimaryFontDialog.open()
                        }
                        FontDialog {
                            id: subtitleListPrimaryFontDialog
                            title: qsTr("Select Subtitle List Primary Font")
                            currentFont: MementoSettings.interfaceSubtitleListPrimaryFont
                            onAccepted: MementoSettings.interfaceSubtitleListPrimaryFont = selectedFont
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
                            checked: MementoSettings.interfaceSubtitleListPrimaryFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSubtitleListPrimaryFont;
                                f.bold = checked;
                                MementoSettings.interfaceSubtitleListPrimaryFont = f;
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
                            checked: MementoSettings.interfaceSubtitleListPrimaryFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSubtitleListPrimaryFont;
                                f.italic = checked;
                                MementoSettings.interfaceSubtitleListPrimaryFont = f;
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
                            text: qsTr("Secondary subtitle font")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            text: MementoSettings.interfaceSubtitleListSecondaryFont.family
                            onClicked: subtitleListSecondaryFontDialog.open()
                        }
                        FontDialog {
                            id: subtitleListSecondaryFontDialog
                            title: qsTr("Select Subtitle List Secondary Font")
                            currentFont: MementoSettings.interfaceSubtitleListSecondaryFont
                            onAccepted: MementoSettings.interfaceSubtitleListSecondaryFont = selectedFont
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
                            checked: MementoSettings.interfaceSubtitleListSecondaryFont.bold
                            onClicked: {
                                const f = MementoSettings.interfaceSubtitleListSecondaryFont;
                                f.bold = checked;
                                MementoSettings.interfaceSubtitleListSecondaryFont = f;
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
                            checked: MementoSettings.interfaceSubtitleListSecondaryFont.italic
                            onClicked: {
                                const f = MementoSettings.interfaceSubtitleListSecondaryFont;
                                f.italic = checked;
                                MementoSettings.interfaceSubtitleListSecondaryFont = f;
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
                            text: qsTr("Background color")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 50
                            contentItem: Rectangle {
                                color: MementoSettings.interfaceSubtitleListBackgroundColor
                                radius: 10
                            }
                            onClicked: subtitleListBackgroundColorDialog.open()
                        }
                        ColorDialog {
                            id: subtitleListBackgroundColorDialog
                            title: qsTr("Select Subtitle List Background Color")
                            options: ColorDialog.ShowAlphaChannel
                            selectedColor: MementoSettings.interfaceSubtitleListBackgroundColor
                            onAccepted: MementoSettings.interfaceSubtitleListBackgroundColor = selectedColor
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Text color")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 50
                            contentItem: Rectangle {
                                color: MementoSettings.interfaceSubtitleListTextColor
                                radius: 10
                            }
                            onClicked: subtitleListTextColorDialog.open()
                        }
                        ColorDialog {
                            id: subtitleListTextColorDialog
                            title: qsTr("Select Subtitle List Text Color")
                            options: ColorDialog.ShowAlphaChannel
                            selectedColor: MementoSettings.interfaceSubtitleListTextColor
                            onAccepted: MementoSettings.interfaceSubtitleListTextColor = selectedColor
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Hover color")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 50
                            contentItem: Rectangle {
                                color: MementoSettings.interfaceSubtitleListHoverColor
                                radius: 10
                            }
                            onClicked: subtitleListHoverColorDialog.open()
                        }
                        ColorDialog {
                            id: subtitleListHoverColorDialog
                            title: qsTr("Select Subtitle List Hover Color")
                            options: ColorDialog.ShowAlphaChannel
                            selectedColor: MementoSettings.interfaceSubtitleListHoverColor
                            onAccepted: MementoSettings.interfaceSubtitleListHoverColor = selectedColor
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Selection color")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 50
                            contentItem: Rectangle {
                                color: MementoSettings.interfaceSubtitleListSelectedColor
                                radius: 10
                            }
                            onClicked: subtitleListSelectedColorDialog.open()
                        }
                        ColorDialog {
                            id: subtitleListSelectedColorDialog
                            title: qsTr("Select Subtitle List Selection Color")
                            options: ColorDialog.ShowAlphaChannel
                            selectedColor: MementoSettings.interfaceSubtitleListSelectedColor
                            onAccepted: MementoSettings.interfaceSubtitleListSelectedColor = selectedColor
                        }
                    }

                    SettingsBoxSeparator {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Hovered selection color")
                        }
                        SettingsButton {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 50
                            contentItem: Rectangle {
                                color: MementoSettings.interfaceSubtitleListSelectedHoverColor
                                radius: 10
                            }
                            onClicked: subtitleListSelectedHoverColorDialog.open()
                        }
                        ColorDialog {
                            id: subtitleListSelectedHoverColorDialog
                            title: qsTr("Select Subtitle List Hovered Selection Color")
                            options: ColorDialog.ShowAlphaChannel
                            selectedColor: MementoSettings.interfaceSubtitleListSelectedHoverColor
                            onAccepted: MementoSettings.interfaceSubtitleListSelectedHoverColor = selectedColor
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
