import QtQuick

// A slider from 0 to 100, with its value in words beside it.
Item {
    id: range
    property real value: 0
    property string now
    property string name
    property real step: 5
    signal moved(real value)

    implicitWidth: 262; implicitHeight: 24
    MouseArea {
        id: track
        x: -6
        width: range.width - Math.max(62, words.implicitWidth) - 12 + 12; height: parent.height
        preventStealing: true
        activeFocusOnTab: true
        Accessible.role: Accessible.Slider
        Accessible.name: range.name
        function go(x: real): void { range.moved(Math.max(0, Math.min(100, (x - 18) / (width - 36) * 100))) }
        onPressed: mouse => go(mouse.x)
        onPositionChanged: mouse => { if (pressed) go(mouse.x) }
        Keys.onLeftPressed: range.moved(Math.max(0, range.value - range.step))
        Keys.onRightPressed: range.moved(Math.min(100, range.value + range.step))
        Slab { id: groove; x: 6; y: 8; width: parent.width - 12; height: 8; radius: 4; high: Tone.well; dent: Qt.vector3d(1, 2, 0.3) }
        Rectangle {
            id: fill
            x: 6; y: 8
            width: 12 + (groove.width - 24) * Math.max(0, Math.min(100, range.value)) / 100; height: 8
            radius: 4
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#8fe4ff" }
                GradientStop { position: 1; color: "#2f9fee" }
            }
        }
        Slab {
            x: fill.x + fill.width - 12; y: 4
            width: 24; height: 16
            radius: 8
            glossy: true
            high: "white"; upper: "#e2f3ff"; lower: "#c5e6fb"; base: "white"
            lit: Qt.vector3d(1, 0, 1)
            drop: Qt.vector3d(2, 6, track.activeFocus ? 0.8 : 0.4)
        }
    }
    PageText { id: words; anchors { right: parent.right; verticalCenter: parent.verticalCenter } wrapMode: Text.NoWrap; text: range.now; font.features: ({ "tnum": 1 }) }
}
