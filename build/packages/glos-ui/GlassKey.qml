import QtQuick

// A round button with a line icon, straight on the glass. It shows its shape under the pointer.
Press {
    id: button
    property alias path: sign.path
    property alias thick: sign.thick
    property alias size: sign.size
    property alias ink: sign.color
    width: 30; height: 30
    opacity: enabled ? 1 : 0.45
    Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.rgba(1, 1, 1, Look.dim ? 0.18 : 0.38); visible: button.enabled && button.lit }
    Glyph { id: sign; anchors.centerIn: parent; size: 16; color: Tone.glassInk }
}
