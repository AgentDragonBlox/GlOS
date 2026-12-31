import GlOS
import QtQuick

// The round light of a switch: blue when on.
Slab {
    property bool on: false
    property string path

    width: 30; height: 30
    glossy: on
    high: on ? "#6fd6ff" : Look.blue ? (Look.night ? Qt.rgba(150 / 255, 190 / 255, 230 / 255, 0.2) : Qt.rgba(0, 28 / 255, 74 / 255, 0.42)) : Qt.rgba(1, 1, 1, 0.14)
    upper: on ? "#1d8fe6" : high
    lower: on ? "#0e74cb" : high
    base: on ? "#3fb4f2" : high
    lit: on ? Qt.vector3d(1, 1, 0.85) : Qt.vector3d(0, 0, 0)
    dent: on ? Qt.vector3d(0, 0, 0) : Qt.vector3d(1, 2, 0.35)
    Glyph { anchors.centerIn: parent; path: parent.path }
}
