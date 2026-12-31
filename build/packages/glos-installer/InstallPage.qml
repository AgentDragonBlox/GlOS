import QtQuick
import GlOS

// One step: what it asks, and room for the answer.
Item {
    id: page
    property string title
    property string sub
    property Item start: null // what a person will want to type in first, if anything
    default property alias answer: room.data
    PageText { id: head; x: 28; y: 25; width: parent.width - 56; size: 24; strong: true; font.letterSpacing: -0.5; text: page.title }
    PageText { id: under; x: 28; y: head.y + head.height + 2; width: parent.width - 56; size: 15; text: page.sub }
    Item { id: room; x: 28; y: under.y + under.height + 20; width: parent.width - 56; height: parent.height - y - 18 }
}
