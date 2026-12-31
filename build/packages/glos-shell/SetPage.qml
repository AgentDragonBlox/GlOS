import GlOS
import QtQuick

// One page: its name, a sentence, and cards of settings below each other.
Flickable {
    id: page
    property string title
    property string help
    default property alias contents: body.data
    signal lead(string to)

    anchors.fill: parent
    contentHeight: body.y + body.height + 20
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    Column {
        id: body
        readonly property real most: Math.max(720, Math.min(1000, page.width * 0.78)) // wider in a large window, but never too long to read
        x: Math.max(narrow ? 14 : 20, (page.width - most) / 2); y: narrow ? 14 : 16
        readonly property bool narrow: page.width < 440
        width: page.width - 2 * x
        spacing: 12
        Column {
            width: parent.width
            spacing: 2
            PageText { width: parent.width; size: 20; strong: true; font.letterSpacing: -0.3; text: page.title }
            PageText { width: parent.width; faint: true; text: page.help }
        }
    }
    ScrollMark { parent: page; view: page }
}
