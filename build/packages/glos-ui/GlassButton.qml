import QtQuick

// A button with a word on it, straight on the glass. 'blue' is for the thing you most likely came to do.
Press {
    id: button
    property bool blue: false
    width: text.implicitWidth + 28; height: 30
    opacity: enabled ? 1 : 0.5
    Slab {
        anchors.fill: parent; radius: height / 2
        glossy: button.blue
        high: button.blue ? (button.lit ? "#46a1ec" : "#2f8fe0") : button.lit ? Qt.rgba(1, 1, 1, Look.dim ? 0.28 : 0.72) : Tone.plate
        upper: button.blue ? "#1470c4" : high; lower: button.blue ? "#0a5fb0" : high; base: button.blue ? "#1c80d2" : high
        lit: Qt.vector3d(1, 0, 0.65); drop: Qt.vector3d(1, 4, button.blue ? 0.35 : 0.16)
    }
    Rectangle { visible: button.activeFocus; anchors { fill: parent; margins: -1.5 } radius: height / 2; color: "transparent"; border { width: 2; color: "white" } } // the keyboard is here. The ring lies a little over the edge, so nothing shines through between them
    GlassText { id: text; visible: !button.blue; anchors.fill: parent; align: Text.AlignHCenter; weight: Font.DemiBold; text: button.name }
    Text { visible: button.blue; anchors.centerIn: parent; color: "white"; text: button.name; font { family: "Inter Variable"; pointSize: 9.75; weight: Font.DemiBold } }
}
