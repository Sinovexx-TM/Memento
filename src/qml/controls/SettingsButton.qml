import QtQuick
import QtQuick.Controls

/* The button on the settings pages (settings concept, Dec 2026).
 * kind: "secondary" (default) = dark grey with a thin border,
 *       "primary" = red, for the one action that starts something,
 *       "outline" = small, see-through with a border (Reset on a row).
 * flat: true reads as "outline" too. A page that sets its own
 * contentItem (the colour swatches) keeps it; only the box changes. */
Button {
    id: btn

    property string kind: btn.flat ? "outline" : "secondary"
    readonly property bool small: btn.kind === "outline"

    hoverEnabled: true
    leftPadding: btn.small ? 10 : (btn.kind === "primary" ? 16 : 14)
    rightPadding: btn.leftPadding
    topPadding: btn.small ? 6 : (btn.kind === "primary" ? 10 : 8)
    bottomPadding: btn.topPadding
    leftInset: 0
    rightInset: 0
    topInset: 0
    bottomInset: 0
    font.pixelSize: btn.small ? 13 : 14
    font.weight: btn.kind === "primary" ? Font.DemiBold : Font.Normal

    background: Rectangle {
        implicitHeight: btn.small ? 30 : 36
        radius: btn.small ? 6 : 8
        color: btn.kind === "primary" ? (btn.down ? "#b8282b" : btn.hovered ? "#e5383b" : "#d62f32") :
               btn.kind === "outline" ? (btn.down ? "#2a2a2f" : btn.hovered ? "#222226" : "transparent") :
               (btn.down ? "#1c1c1f" : btn.hovered ? "#2c2c31" : "#232326")
        border.width: btn.kind === "primary" ? 0 : 1
        border.color: btn.visualFocus ? "#ffffff" :
                      btn.kind === "outline" ? (btn.hovered ? "#55555c" : "#3a3a40") :
                      (btn.hovered ? "#44444b" : "#34343a")
        opacity: btn.enabled ? 1 : 0.4
    }

    contentItem: Text {
        text: btn.text
        font: btn.font
        color: btn.kind === "primary" ? "#ffffff" :
               btn.kind === "outline" ? "#d4d4d8" : "#f2f2f2"
        opacity: btn.enabled ? 1 : 0.5
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
}
