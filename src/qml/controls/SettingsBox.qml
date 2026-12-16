import QtQuick
import QtQuick.Controls
import Ripose.Memento

/* A section on a settings page: a rounded dark card with its title above.
 * Use shown instead of visible: settings search hides boxes that don't
 * match with searchHidden, and while searching the title starts with
 * crumb (where the box lives, e.g. "Subtitles › Look"). */
GroupBox {
    id: root

    property bool shown: true
    property bool searchHidden: false
    property string crumb: ""
    property bool showCrumb: false

    visible: root.shown && !root.searchHidden

    topPadding: (root.title.length > 0 ? boxLabel.implicitHeight + 10 : 0) + 16
    leftPadding: 18
    rightPadding: 18
    bottomPadding: 16

    label: Label {
        id: boxLabel
        x: 4
        width: root.width - 8
        text: root.showCrumb && root.crumb.length > 0 ?
            "<font color='#8a8a90'>" + root.crumb + " › </font>" + root.title :
            root.title
        textFormat: Text.StyledText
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
