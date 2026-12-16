import QtQuick
import Ripose.Memento

/* The button used on the Library, Manga and list pages (UI refresh):
 * active = primary white with dark text (selected, +1, main action),
 * accent = primary red (starts something big), otherwise secondary:
 * see-through with a thin border that fills in on hover. */
Rectangle {
    id: button

    property string text: ""
    property bool active: false
    property bool accent: false
    property int fontSize: 13
    /* A rounded play triangle before the text */
    property bool playIcon: false
    signal clicked()

    implicitWidth: label.implicitWidth + 28 + (playIcon ? playCanvas.width + 9 : 0)
    implicitHeight: 34
    radius: Theme.radiusButton
    color: accent ? (area.pressed ? Theme.accentPressed : area.containsMouse ? Theme.accentHover : Theme.accent) :
           active ? (area.containsMouse ? "#ffffff" : "#e8e8ea") :
           (area.pressed ? Theme.raisedHover : area.containsMouse ? Theme.raised : "transparent")
    border.width: accent || active ? 0 : 1
    border.color: area.containsMouse ? "#2effffff" : Theme.borderStrong
    opacity: enabled ? 1 : 0.4

    Behavior on color { ColorAnimation { duration: Theme.fast } }

    Canvas {
        id: playCanvas
        visible: button.playIcon
        width: Math.round(button.fontSize * 0.8)
        height: Math.round(button.fontSize * 0.9)
        anchors.verticalCenter: parent.verticalCenter
        x: (button.width - button.implicitWidth) / 2 + 12
        readonly property color fill: label.color
        onFillChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const r = Math.min(width, height) * 0.16;
            ctx.reset();
            ctx.fillStyle = fill;
            ctx.strokeStyle = fill;
            ctx.lineJoin = "round";
            ctx.lineWidth = 2 * r;
            ctx.beginPath();
            ctx.moveTo(r, r);
            ctx.lineTo(width - r, height / 2);
            ctx.lineTo(r, height - r);
            ctx.closePath();
            ctx.fill();
            ctx.stroke();
        }
    }

    Text {
        id: label
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: button.playIcon ? (playCanvas.width + 9) / 2 : 0
        text: button.text
        color: button.active && !button.accent ? Theme.textOnLight : Theme.text
        font.family: Theme.font
        font.pixelSize: button.fontSize
        font.weight: button.active || button.accent ? Font.DemiBold : Font.Normal
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
