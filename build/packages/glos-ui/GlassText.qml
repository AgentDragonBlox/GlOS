import QtQuick

// Words straight on a window's clear glass: a soft glow behind them by day, a soft shade on dark glass.
Shaded {
    id: words

    property alias text: label.text
    property alias elide: label.elide
    property alias align: label.horizontalAlignment
    property alias font: label.font
    property real size: 13
    property int weight: Font.Medium

    shade: Look.dim ? Qt.rgba(0, 8 / 255, 24 / 255, 1) : "white"
    strength: Look.dim ? 0.65 : 0.85
    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    Text {
        id: label
        width: words.width; height: words.height
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        color: Tone.glassInk
        textFormat: Text.PlainText
        font { family: "Inter Variable"; pointSize: words.size * 0.75; weight: words.weight }
    }
}
