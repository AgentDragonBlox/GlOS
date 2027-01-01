import QtQuick

// A switch.
Press {
    id: flip
    property bool on: false
    width: 40; height: 22
    opacity: enabled ? 1 : 0.5
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: on
    Slab {
        anchors.fill: parent
        glossy: flip.on
        high: flip.on ? "#6fd6ff" : Tone.off; upper: flip.on ? "#1d8fe6" : high; lower: flip.on ? "#0e74cb" : high; base: flip.on ? "#3fb4f2" : high
        dent: Qt.vector3d(1, 3, 0.45)
    }
    Slab {
        x: flip.on ? 16 : 2; y: 2
        width: 22; height: 18
        glossy: true
        high: "white"; upper: "#dff1fd"; lower: "#c6e5f8"; base: "white"
        drop: Qt.vector3d(1, 4, 0.45)
        Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    }
    Rectangle { anchors { fill: parent; margins: -1.5 } radius: height / 2; color: "transparent"; border { width: 2; color: "#4aa8ee" } visible: flip.activeFocus }
}
