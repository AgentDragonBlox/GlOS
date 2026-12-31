import QtQuick
import GlOS

// A piece of clear glass on a page of the installer. 'on' is the one that is picked, 'edge' how thick its blue line is.
Slab {
    id: card
    property bool on: false
    property real edge: 0
    radius: 14
    function glass(day: real, night: real): color { return Tone.night ? on ? Qt.rgba(80 / 255, 170 / 255, 240 / 255, night) : Qt.rgba(1, 1, 1, night) : Qt.rgba(1, 1, 1, day) }
    high: on ? glass(0.68, 0.34) : shone ? glass(0.46, 0.17) : glass(0.30, 0.10)
    base: on ? glass(0.46, 0.22) : shone ? glass(0.32, 0.12) : glass(0.17, 0.06)
    lit: Qt.vector3d(1, 0.7, Tone.night ? 0.42 : 0.95)
    ring: Qt.vector2d(0.8, Tone.night ? 0.16 : 0.40)
    drop: on && !Tone.night ? Qt.vector3d(1, 5, 0.16) : Qt.vector3d(0, 0, 0)
    property bool shone: false
    Rectangle { visible: card.edge > 0; anchors.fill: parent; radius: card.radius; color: "transparent"; border { width: card.edge; color: "#2f9fe8" } }
}
