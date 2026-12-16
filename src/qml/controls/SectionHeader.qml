import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/* Top of a settings page: big title, one line on what's in it, and tabs
 * when the page has them */
ColumnLayout {
    id: root

    property string title
    property string subtitle
    property var tabs: []
    property int tab: 0

    signal tabClicked(int index)

    spacing: 4

    Label {
        Layout.fillWidth: true
        text: root.title
        color: "#f2f2f2"
        font.pixelSize: 24
        font.bold: true
    }

    Label {
        Layout.fillWidth: true
        visible: root.subtitle.length > 0
        text: root.subtitle
        color: "#8a8a90"
        font.pixelSize: 13
        wrapMode: Text.Wrap
    }

    Row {
        Layout.topMargin: 10
        visible: root.tabs.length > 0
        spacing: 22

        Repeater {
            model: root.tabs
            delegate: Item {
                id: tabItem
                required property string modelData
                required property int index
                readonly property bool current: root.tab === tabItem.index
                width: tabText.implicitWidth
                height: tabText.implicitHeight + 10

                Text {
                    id: tabText
                    text: tabItem.modelData
                    color: tabItem.current ? "#ffffff" : tabArea.containsMouse ? "#d8d8dc" : "#8a8a90"
                    font.pixelSize: 14
                    font.bold: tabItem.current
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 2
                    radius: 1
                    color: "#e50914"
                    visible: tabItem.current
                }
                MouseArea {
                    id: tabArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tabClicked(tabItem.index)
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        visible: root.tabs.length > 0
        height: 1
        color: "#26262b"
    }
}
