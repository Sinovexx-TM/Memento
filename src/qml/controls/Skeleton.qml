import QtQuick
import Ripose.Memento

/* Fork: loading placeholder, a surface-coloured block with a soft shimmer
 * moving across it (UI refresh: replaces the coloured dots). */
Rectangle {
    id: root

    radius: Theme.radiusCard
    color: Theme.surface
    clip: true

    Rectangle {
        id: shine
        width: root.width * 0.6
        height: root.height
        x: -width
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#00ffffff" }
            GradientStop { position: 0.5; color: "#0affffff" }
            GradientStop { position: 1.0; color: "#00ffffff" }
        }

        NumberAnimation on x {
            from: -shine.width
            to: root.width
            duration: 1200
            loops: Animation.Infinite
            running: root.visible
        }
    }
}
