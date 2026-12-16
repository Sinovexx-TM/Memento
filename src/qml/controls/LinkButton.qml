import QtQuick

/* Grey text that underlines on hover, for small actions on settings pages */
Text {
    id: root

    signal clicked()

    color: !root.enabled ? "#55555a" : area.containsMouse ? "#ffffff" : "#a8a8ae"
    font.pixelSize: 13
    font.underline: area.containsMouse && root.enabled

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
