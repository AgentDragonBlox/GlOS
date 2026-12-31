import GlOS
import QtQuick

// A glass tube that fills from the left with water while something is copied. 'part' is from 0 to 1.
Item {
    id: tube
    property real part: 0
    property bool moving: false
    implicitHeight: 14
    Accessible.role: Accessible.ProgressBar
    Accessible.name: Math.round(part * 100) + "%"
    Slab { anchors.fill: parent; radius: height / 2; high: Tone.well; dent: Qt.vector3d(1, 3, 0.3); ring: Qt.vector2d(1, 0.35) }
    Item {
        x: 2; y: 2; height: parent.height - 4
        width: Math.max(height, (parent.width - 4) * Math.max(0, Math.min(1, tube.part)))
        visible: tube.part > 0 || tube.moving
        clip: true
        Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
        Slab { anchors.fill: parent; radius: height / 2; glossy: true; high: "#8fe4ff"; upper: "#3fb0f0"; lower: "#1c86dc"; base: "#5cc6f8"; lit: Qt.vector3d(1, 0, 0.8) }
        Rectangle { // a light passing through, so it is seen to be working
            visible: tube.moving
            width: 90; height: parent.height
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0) } GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.45) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) } }
            NumberAnimation on x { running: tube.moving && tube.visible; loops: Animation.Infinite; from: -90; to: tube.width; duration: 2600; easing.type: Easing.InOutQuad }
        }
    }
}
