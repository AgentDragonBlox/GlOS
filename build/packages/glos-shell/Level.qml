import GlOS
import QtQuick

// A slider with its name and how it stands now.
Item {
    id: level

    property string name
    property string now
    property real value: 0 // 0 to 100
    property bool faded: false
    signal moved(real value)

    height: 32

    Words { height: 16; size: 12.5; weight: Font.DemiBold; text: level.name }
    Words { anchors.right: parent.right; height: 16; size: 12.5; weight: Font.Normal; text: level.now }

    MouseArea {
        id: track
        x: -6; y: 16
        width: parent.width + 12; height: 24
        hoverEnabled: true
        preventStealing: true
        activeFocusOnTab: true
        Accessible.role: Accessible.Slider
        Accessible.name: level.name
        function go(x: real): void { level.moved(Math.max(0, Math.min(100, (x - 18) / (width - 36) * 100))) }
        onPressed: mouse => go(mouse.x)
        onPositionChanged: mouse => { if (pressed) go(mouse.x) }
        onWheel: wheel => { const n = Roll.level(wheel); if (n) level.moved(Math.max(0, Math.min(100, level.value + n * 5))) }
        Keys.onLeftPressed: level.moved(Math.max(0, level.value - 5))
        Keys.onRightPressed: level.moved(Math.min(100, level.value + 5))

        Slab {
            id: groove
            x: 6; y: 8
            width: parent.width - 12; height: 8
            radius: 5
            high: Look.black ? Qt.rgba(1, 1, 1, 0.15) : Look.blue ? Qt.rgba(0, 28 / 255, 74 / 255, 0.30) : Qt.rgba(0, 14 / 255, 32 / 255, 0.38)
            dent: Qt.vector3d(1, 3, 0.45)
            lip: Look.black ? 0.10 : 0.20
        }
        Rectangle {
            id: fill
            x: 6; y: 8
            width: 12 + (groove.width - 24) * level.value / 100; height: 8
            radius: 4
            opacity: level.faded ? 0.35 : 1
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
}
