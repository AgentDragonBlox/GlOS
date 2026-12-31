import GlOS
import QtQuick

// A card of settings that belong together, with a name above it if it needs one.
Column {
    id: group
    property string title
    default property alias rows: list.data
    function shine(): void { glow.restart() } // shows which one was meant

    width: parent?.width ?? 0
    PageText { visible: group.title !== ""; x: 14; topPadding: 2; bottomPadding: 6; strong: true; text: group.title }
    Rectangle {
        width: parent.width; height: list.height + 4
        radius: 13
        color: Tone.card
        Rectangle { id: halo; anchors.fill: parent; radius: 13; color: "transparent"; border { width: 2; color: "#3fa4f0" } opacity: 0; SequentialAnimation { id: glow; NumberAnimation { target: halo; property: "opacity"; to: 1; duration: 260 } PauseAnimation { duration: 700 } NumberAnimation { target: halo; property: "opacity"; to: 0; duration: 700 } } }
        Column { id: list; x: 14; y: 2; width: parent.width - 28 }
    }
}
