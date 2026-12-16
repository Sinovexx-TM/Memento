import QtQuick
import QtQuick.Controls
import Ripose.Memento

/* Fork: ghost icon button with a tooltip (UI refresh). No background until
 * hover. icon = a name from res/images ("lucide-folder" ...). */
Rectangle {
    id: root

    property string icon: ""
    property string tooltip: ""
    property int iconSize: 18
    /* Bordered (secondary) instead of ghost */
    property bool outlined: false
    property bool padSelected: false
    signal clicked()

    implicitWidth: 36
    implicitHeight: 36
    radius: Theme.radiusButton
    color: area.pressed ? Theme.raisedHover : area.containsMouse || padSelected ? Theme.raised : "transparent"
    border.width: outlined || padSelected ? 1 : 0
    border.color: padSelected ? "white" : Theme.borderStrong
    opacity: enabled ? 1 : 0.4

    Behavior on color { ColorAnimation { duration: Theme.fast } }

    Image {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
        source: root.icon.length > 0 ?
                    Utils.toImageProvider(root.icon, area.containsMouse ? Theme.text : Theme.text2) : ""
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    ToolTip.visible: area.containsMouse && root.tooltip.length > 0
    ToolTip.text: root.tooltip
    ToolTip.delay: 400
}
