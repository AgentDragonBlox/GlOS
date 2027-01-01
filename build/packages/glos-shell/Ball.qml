import GlOS
import QtQuick

// A ball of glass with a sign in it: full of blue water while something is on, empty while it is off.
Slab {
    id: ball
    property bool on: false
    property bool bright: false // pointed at
    property string kind
    property int level: 4
    readonly property color empty: Qt.rgba(1, 1, 1, bright ? 0.24 : 0.13)
    glossy: on
    high: on ? "#9fe9ff" : empty; upper: on ? (bright ? "#56b9f8" : "#3aa9f2") : empty; lower: on ? (bright ? "#3496ea" : "#1c83dc") : empty; base: on ? "#62cefa" : empty
    lit: on ? Qt.vector3d(1, 1, 0.9) : Qt.vector3d(1, 0.7, 0.35)
    ring: Qt.vector2d(0.8, on ? 0.30 : 0.16)
    drop: on ? Qt.vector3d(1, 5, 0.28) : Qt.vector3d(0, 0, 0)
    Mark { anchors.centerIn: parent; kind: ball.kind; level: ball.level; scale: ball.width > 44 ? 1.15 : 0.95 }
}
