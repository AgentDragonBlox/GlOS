import GlOS
import QtQuick

// A card of settings that belong together, with a name above it if it needs one.
Column {
    id: group
    property string title
    default property alias rows: list.data

    width: parent?.width ?? 0
    PageText { visible: group.title !== ""; x: 14; topPadding: 2; bottomPadding: 6; strong: true; text: group.title }
    Rectangle {
        width: parent.width; height: list.height + 4
        radius: 13
        color: Tone.card
        Column { id: list; x: 14; y: 2; width: parent.width - 28 }
    }
}
