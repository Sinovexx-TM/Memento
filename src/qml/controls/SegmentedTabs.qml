import QtQuick
import Ripose.Memento

/* Fork: pill-shaped segmented tabs (UI refresh). model = [{ key, label,
 * count }] (count optional, shown muted after the label); the active tab
 * is a filled raised pill. */
Rectangle {
    id: root

    property var model: []
    property string current: ""
    signal picked(string key)

    implicitWidth: tabRow.implicitWidth + 8
    implicitHeight: 38
    radius: height / 2
    color: Theme.surface
    border.width: 1
    border.color: Theme.border

    Row {
        id: tabRow
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: root.model
            delegate: Rectangle {
                id: tab
                required property var modelData
                readonly property bool active: tab.modelData.key === root.current

                implicitWidth: label.implicitWidth + 28
                implicitHeight: 30
                radius: height / 2
                color: tab.active ? Theme.raisedHover : area.containsMouse ? Theme.raised : "transparent"

                Behavior on color { ColorAnimation { duration: Theme.fast } }

                Text {
                    id: label
                    anchors.centerIn: parent
                    textFormat: Text.StyledText
                    text: tab.modelData.label +
                          (tab.modelData.count !== undefined ?
                               "&nbsp;&nbsp;<font color='" + Theme.text3 + "'>" + tab.modelData.count + "</font>" : "")
                    color: tab.active ? Theme.text : Theme.text2
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.weight: tab.active ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(tab.modelData.key)
                }
            }
        }
    }
}
