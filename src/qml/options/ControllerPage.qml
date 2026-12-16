import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Ripose.Memento

/* Settings > Keys > Controller: the controller layout (this was also under
 * Tools > Controls; it's only here now) */
ScrollView {
    id: root
    clip: true
    contentWidth: availableWidth

    ColumnLayout {
        x: 24
        width: root.availableWidth - 48
        spacing: 16

        SectionHeader {
            Layout.fillWidth: true
            Layout.topMargin: 20
            title: qsTr("Controller")
            subtitle: qsTr("What each button does with a game controller.")
        }

        ControllerDiagram {
            Layout.fillWidth: true
            Layout.bottomMargin: 16
        }
    }
}
