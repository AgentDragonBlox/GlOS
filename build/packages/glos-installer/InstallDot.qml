import QtQuick
import QtQuick.Shapes
import GlOS

// Where a step stands: a small dot, a bright one, or a tick.
Item {
    id: dot
    property bool done: false
    property bool now: false
    property color ink: Tone.ink
    width: 16; height: 16
    Rectangle { visible: !dot.done && !dot.now; anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: dot.ink; opacity: 0.62 }
    Slab { visible: dot.now && !dot.done; anchors.fill: parent; high: "white"; drop: Qt.vector3d(1, 2, 0.24); Rectangle { anchors.centerIn: parent; width: 7; height: 7; radius: 4; color: "#1d8fe6" } }
    Slab {
        visible: dot.done
        anchors.fill: parent
        glossy: true
        high: "#6fd6ff"; upper: "#1d8fe6"; lower: "#0e74cb"; base: "#3fb4f2"
        lit: Qt.vector3d(1, 1, 0.8); drop: Qt.vector3d(1, 2, 0.24)
        Shape {
            anchors.centerIn: parent
            width: 12; height: 12
            scale: 10 / 12
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeColor: "white"; strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: "M2.5 6.5l2.5 2.5 4.5-5.5" } }
        }
    }
}
