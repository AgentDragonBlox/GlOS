import GlOS
import QtQuick

// A card with a picture and the one thing to know about the page.
Rectangle {
    id: banner
    property url picture
    property string head
    property string text
    property bool face: false
    default property alias control: side.data
    width: parent?.width ?? 0; height: Math.max(80, words.height + 28)
    radius: 13
    color: Tone.card
    SetFace { visible: banner.face; x: 19; anchors.verticalCenter: parent.verticalCenter; width: 54; height: 54 }
    Image { visible: !banner.face; x: 16; anchors.verticalCenter: parent.verticalCenter; width: 60; height: 56; fillMode: Image.PreserveAspectFit; source: banner.picture; sourceSize: Qt.size(160, 150); cache: false }
    Column {
        id: words
        x: 90; anchors.verticalCenter: parent.verticalCenter
        width: side.x - x - 12
        PageText { width: parent.width; size: 16; strong: true; text: banner.head }
        PageText { width: parent.width; faint: true; text: banner.text }
    }
    Row { id: side; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 8 }
}
