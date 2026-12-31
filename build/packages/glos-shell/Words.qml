import GlOS
import QtQuick

// White words with the soft shade that keeps them readable on glass.
Shaded {
    id: words

    property alias text: label.text
    property alias color: label.color
    property alias elide: label.elide
    property alias align: label.horizontalAlignment
    property alias lines: label.maximumLineCount
    property real size: 14
    property int weight: Font.Medium

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    Text {
        id: label
        width: words.width
        height: words.height
        verticalAlignment: Text.AlignVCenter
        color: "white"
        textFormat: Text.PlainText
        wrapMode: maximumLineCount > 1 ? Text.Wrap : Text.NoWrap
        font { family: "Inter Variable"; pointSize: words.size * 0.75; weight: words.weight + 90 } // light on dark looks thinner than it is
    }
}
