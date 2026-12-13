import QtQuick
import QtQuick.Controls
import Ripose.Memento

/* A section on a settings page: a rounded dark card with its title above */
GroupBox {
    id: root

    topPadding: (root.title.length > 0 ? boxLabel.implicitHeight + 10 : 0) + 16
    leftPadding: 18
    rightPadding: 18
    bottomPadding: 16

    label: Label {
        id: boxLabel
        x: 4
        width: root.width - 8
        text: root.title
        color: "#f2f2f2"
        font.pixelSize: 15
        font.bold: true
        elide: Text.ElideRight
    }

    background: Rectangle {
        y: root.title.length > 0 ? boxLabel.implicitHeight + 10 : 0
        width: root.width
        height: root.height - y
        color: "#1c1c20"
        border.color: "#2a2a2f"
        radius: 12
    }
}
