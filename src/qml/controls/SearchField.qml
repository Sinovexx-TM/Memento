import QtQuick
import QtQuick.Controls
import Ripose.Memento

/* Fork: search box for the list pages (UI refresh): surface pill with a
 * search icon and a clear button. */
Rectangle {
    id: root

    property alias text: field.text
    property string placeholder: qsTr("Search")

    implicitWidth: 240
    implicitHeight: 36
    radius: Theme.radiusButton
    color: Theme.surface
    border.width: 1
    border.color: field.activeFocus ? "#33ffffff" : Theme.border

    Image {
        id: icon
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        sourceSize: Qt.size(32, 32)
        source: Utils.toImageProvider("lucide-search", Theme.text3)
    }

    TextField {
        id: field
        anchors {
            left: icon.right
            right: clear.left
            verticalCenter: parent.verticalCenter
            leftMargin: 6
        }
        placeholderText: root.placeholder
        placeholderTextColor: Theme.text3
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 13
        background: null
        leftPadding: 2
        rightPadding: 2
        Keys.onEscapePressed: event => {
            if (field.text.length > 0) {
                field.text = "";
                event.accepted = true;
            } else {
                event.accepted = false;
            }
        }
    }

    IconButton {
        id: clear
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        iconSize: 14
        icon: "lucide-x"
        tooltip: qsTr("Clear")
        visible: field.text.length > 0
        onClicked: field.text = ""
    }
}
