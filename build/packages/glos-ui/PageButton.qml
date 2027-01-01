import QtQuick

// A button on a page. The blue one is what most people will want next.
Press {
    id: button
    property bool blue: false
    property bool clear: false // glass, instead of white
    implicitWidth: label.implicitWidth + 28; implicitHeight: 28
    opacity: enabled ? 1 : 0.5
    Slab {
        anchors.fill: parent
        radius: height / 2
        glossy: button.blue
        high: button.blue ? (button.lit ? "#46a1ec" : "#2f8fe0") : Tone.night ? Qt.rgba(1, 1, 1, button.lit ? 0.22 : 0.14) : button.clear ? Qt.rgba(1, 1, 1, button.pressed ? 0.36 : button.lit ? 0.78 : 0.52) : button.pressed ? "#d8ebf8" : "white"
        upper: button.blue ? "#1470c4" : high; lower: button.blue ? (button.pressed ? "#084f94" : "#0a5fb0") : base
        base: button.blue ? "#1c80d2" : Tone.night ? high : button.clear ? Qt.rgba(1, 1, 1, button.lit ? 0.52 : 0.30) : button.lit ? "#cfe8f8" : "#e6f3fc"
        lit: Qt.vector3d(1, 0, button.blue ? 0.7 : Tone.night ? 0.28 : 1)
        drop: button.blue ? Qt.vector3d(1, 4, 0.3) : Tone.night ? Qt.vector3d(0, 0, 0) : Qt.vector3d(1, 3, button.clear ? 0.16 : 0.26)
    }
    Rectangle { anchors { fill: parent; margins: -1.5 } radius: height / 2; color: "transparent"; border { width: 2; color: "#4aa8ee" } visible: button.activeFocus }
    PageText { id: label; anchors.centerIn: parent; wrapMode: Text.NoWrap; strong: true; text: button.name; color: button.blue ? "white" : Tone.ink }
}
