import QtQuick
import QtQuick.Controls

/* The on/off switch on the settings pages (settings concept, Dec 2026):
 * a 46 x 26 pill, red when on, grey when off, with a white knob that
 * slides across. Same API as Switch, so pages only change the type. */
Switch {
    id: sw

    padding: 0
    spacing: 10
    hoverEnabled: true

    indicator: Rectangle {
        implicitWidth: 46
        implicitHeight: 26
        x: sw.text.length > 0 ? sw.leftPadding : (sw.width - width) / 2
        y: sw.topPadding + (sw.availableHeight - height) / 2
        radius: 13
        color: sw.checked ? (sw.hovered ? "#ef4a4d" : "#e5383b") :
                            (sw.hovered ? "#4a4a52" : "#3f3f46")
        border.width: sw.visualFocus ? 2 : 0
        border.color: "#ffffff"
        opacity: sw.enabled ? 1 : 0.4

        Behavior on color { ColorAnimation { duration: 120 } }

        Rectangle {
            width: 20
            height: 20
            radius: 10
            y: 3
            x: sw.checked ? parent.width - width - 3 : 3
            color: "#ffffff"

            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }

    contentItem: Text {
        leftPadding: sw.text.length > 0 ? sw.indicator.width + sw.spacing : 0
        text: sw.text
        visible: sw.text.length > 0
        color: sw.enabled ? "#f2f2f2" : "#77777d"
        font.pixelSize: 14
        verticalAlignment: Text.AlignVCenter
    }
}
