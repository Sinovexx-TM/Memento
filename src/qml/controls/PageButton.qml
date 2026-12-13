import QtQuick

/* The button used on the Library, Manga and list pages.
 * active = white (selected tab, +1), accent = red (starts something big). */
Rectangle {
    id: button

    property string text: ""
    property bool active: false
    property bool accent: false
    property int fontSize: 13
    /* A rounded play triangle before the text */
    property bool playIcon: false
    signal clicked()

    implicitWidth: label.implicitWidth + 24 + (playIcon ? playCanvas.width + 9 : 0)
    implicitHeight: 32
    radius: 4
    color: accent ? (area.containsMouse ? "#ff5052" : "#e5383b") :
           active ? (area.containsMouse ? "#ffffff" : "#e6e6e6") :
           (area.containsMouse ? "#4d4d4d" : "#2e2e2e")
    opacity: enabled ? 1 : 0.4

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
        color: button.active && !button.accent ? "#141414" : "#f2f2f2"
        font.pixelSize: button.fontSize
        font.bold: button.active
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
