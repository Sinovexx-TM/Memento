import QtQuick
import QtQuick.Controls
import Ripose.Memento

/* Fork: small pill for tags ("Rewatch", "Airing", "No text", "80% known").
 * tone: "neutral", "accent", "success", "warning", "danger". An optional dot
 * in front; tooltip when set. */
Rectangle {
    id: root

    property string text: ""
    property string tone: "neutral"
    property bool dot: false
    property string tooltip: ""

    readonly property color toneColor: tone === "accent" ? Theme.accent :
                                       tone === "success" ? Theme.success :
                                       tone === "warning" ? Theme.warning :
                                       tone === "danger" ? Theme.danger : Theme.text2

    implicitWidth: row.implicitWidth + 16
    implicitHeight: 20
    radius: height / 2
    color: tone === "neutral" ? "#cc1f1f23" : Qt.rgba(toneColor.r, toneColor.g, toneColor.b, 0.16)
    border.width: 1
    border.color: tone === "neutral" ? Theme.borderStrong : Qt.rgba(toneColor.r, toneColor.g, toneColor.b, 0.35)

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5

        Rectangle {
            visible: root.dot
            width: 6
            height: 6
            radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: root.toneColor
        }
        Text {
            text: root.text
            color: root.tone === "neutral" ? Theme.text : Qt.lighter(root.toneColor, 1.25)
            font.family: Theme.font
            font.pixelSize: 11
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    HoverHandler {
        id: hover
        enabled: root.tooltip.length > 0
    }
    ToolTip.visible: hover.hovered && root.tooltip.length > 0
    ToolTip.text: root.tooltip
    ToolTip.delay: 400
}
