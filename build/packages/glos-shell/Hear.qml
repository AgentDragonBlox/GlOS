import GlOS
import QtQuick

// Plays a sound of GlOS to hear what it is like. Rings run from it as from a drop.
Press {
    id: hear
    property string sound
    width: 26; height: 26
    onUsed: { Sounds.hear(sound); rings.restart() }
    Repeater {
        model: 2
        Rectangle {
            required property int index
            readonly property real far: Math.max(0, Math.min(1, hear.run * 1.4 - index * 0.4))
            anchors.centerIn: parent
            width: 26 + 18 * far; height: width; radius: width / 2
            color: "transparent"
            border { width: 1.5; color: "#3fa4f0" }
            opacity: far > 0 ? 0.8 * (1 - far) : 0
        }
    }
    property real run: 0
    NumberAnimation { id: rings; target: hear; property: "run"; from: 0; to: 1; duration: 900; easing.type: Easing.OutQuad }
    Rectangle { anchors.fill: parent; radius: height / 2; color: Tone.under; opacity: hear.lit ? 1 : 0.6; border { width: hear.activeFocus ? 2 : 0; color: "#4aa8ee" } }
    Glyph { anchors.centerIn: parent; anchors.horizontalCenterOffset: 1; size: 11; solid: true; path: Icons.play; color: Tone.ink }
}
