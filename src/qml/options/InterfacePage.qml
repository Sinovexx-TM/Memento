import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Ripose.Memento

Page {
    id: root

    property int preferredWidth: 600
    property int groupSpacing: 10

    /* A still of the video for the subtitle preview, or "" */
    property string previewFrame: ""

    /* A setting as a slider, the value in plain words on the right */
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

    /* A colour you can click, its name under it */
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

    footer: ColumnLayout {
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            visible: Features.isUnix && !scrollView.atBottom
            color: MementoPalette.border
            height: 1
        }

        DialogButtonBox {
            id: buttonBoxFooter
            Layout.fillWidth: true
            standardButtons: DialogButtonBox.Apply |
                             DialogButtonBox.RestoreDefaults |
                             DialogButtonBox.Reset

            onApplied: MementoSettings.writeInterfaceSettings()
            onClicked: function(button) {
                if (button === standardButton(DialogButtonBox.Reset))
                {
                    MementoSettings.loadInterfaceSettings();
                }
                else if (button === standardButton(DialogButtonBox.RestoreDefaults))
                {
                    MementoSettings.defaultInterfaceSettings();
                }
            }
        }
    }

    ScrollView {
        id: scrollView
        anchors.fill: parent
        contentWidth: scrollView.contentWidth
        leftPadding: root.groupSpacing
        rightPadding: root.groupSpacing
        clip: true

        readonly property bool atBottom:
            (ScrollBar.vertical.position + ScrollBar.vertical.size) >= 0.99

        ColumnLayout {
            id: scrollViewLayout
            width: parent.width
            spacing: root.groupSpacing

            SettingsBox {
                id: themeBox
                Layout.preferredWidth: root.preferredWidth
                Layout.topMargin: root.groupSpacing
                Layout.alignment: Qt.AlignHCenter
                visible: Features.isUnix
                title: qsTr("Theme")

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Use system icons")
                        }
                        Switch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSystemIcons
                            onClicked: MementoSettings.interfaceSystemIcons = checked
                        }
                    }
                }
            }

            SettingsBox {
                id: subtitleBox
                Layout.preferredWidth: root.preferredWidth
                Layout.topMargin: themeBox.visible ? 0 : root.groupSpacing
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Subtitle")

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
                        Button {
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
                        Switch {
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
                        Switch {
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
                id: searchBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Search")

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Term Expression Font")
                        }
                        Button {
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
                        Switch {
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
                        Switch {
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
                        Button {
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
                        Switch {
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
                        Switch {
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
                        Button {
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
                        Switch {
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
                        Switch {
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
                        Button {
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
                        Switch {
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
                        Switch {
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
                        Button {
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
                        Switch {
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
                        Switch {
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
                        Button {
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
                        Switch {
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
                        Switch {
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
                id: popupBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Popup")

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
                id: subtitleListBox
                Layout.preferredWidth: root.preferredWidth
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Subtitle List")

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Open in a separate window")
                        }
                        Switch {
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
                        Switch {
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
                        Button {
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
                        Switch {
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
                        Switch {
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
                        Button {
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
                        Switch {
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
                        Switch {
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
                        Button {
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
                        Button {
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
                        Button {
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
                        Button {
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
                        Button {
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

            SettingsBox {
                id: auxiliarySearchBox
                Layout.preferredWidth: root.preferredWidth
                Layout.bottomMargin: root.groupSpacing
                Layout.alignment: Qt.AlignHCenter
                title: qsTr("Auxiliary Search")

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.groupSpacing

                    RowLayout {
                        Label {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            text: qsTr("Open in a separate window")
                        }
                        Switch {
                            Layout.alignment: Qt.AlignRight
                            checked: MementoSettings.interfaceSearchWindow
                            onClicked: MementoSettings.interfaceSearchWindow = checked
                        }
                    }
                }
            }
        }
    }
}
