import QtQuick
import GlOS

// A glass tube, filled from the left with green light. 'part' is from 0 to 1. With 'first', that share of it comes
// before the green, in blue: what stays on the disk.
Item {
    id: tube
    property real part: 1
    property real first: 0
    property bool moving: false
    Slab { anchors.fill: parent; high: Tone.night ? "#0a1a2f" : "#cfe2ef"; base: Tone.night ? "#1c3350" : "#eef7fc"; dent: Qt.vector3d(1, 3, 0.32) }
    Item {
        visible: tube.first > 0
        clip: true
        width: parent.width * tube.first; height: parent.height
        Slab { width: tube.width; height: parent.height; glossy: true; high: "#8fd3ff"; upper: "#3b9cec"; lower: "#1a78d2"; base: "#4fb4f6" }
    }
    Item {
        visible: tube.first > 0
        clip: true
        x: parent.width * tube.first; width: parent.width - x; height: parent.height
        Slab { x: -parent.x; width: tube.width; height: parent.height; glossy: true; high: "#8ff0cf"; upper: "#2fc79c"; lower: "#12a47c"; base: "#46dcb0" }
    }
    Rectangle { visible: tube.first > 0; x: parent.width * tube.first - 1; width: 2; height: parent.height; color: Qt.rgba(1, 1, 1, 0.85) }
    Item {
        visible: tube.first === 0
        clip: true
        width: parent.width * tube.part; height: parent.height
        Behavior on width { enabled: tube.moving; NumberAnimation { duration: 500 } }
        Slab { width: Math.max(parent.width, tube.height); height: parent.height; glossy: true; high: "#8ff0cf"; upper: "#2fc79c"; lower: "#12a47c"; base: "#46dcb0" }
        Rectangle { // a light passing through, so it is seen to be working
            visible: tube.moving
            width: 120; height: parent.height
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0) } GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.45) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) } }
            NumberAnimation on x { running: tube.moving; loops: Animation.Infinite; from: -120; to: tube.width; duration: 2800; easing.type: Easing.InOutQuad }
        }
    }
    Rectangle {
        anchors { fill: parent; margins: 1 }
        radius: height / 2
        gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.5) } GradientStop { position: 0.4; color: Qt.rgba(1, 1, 1, 0.1) } GradientStop { position: 0.41; color: Qt.rgba(1, 1, 1, 0) } }
    }
}
