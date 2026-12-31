import QtQuick

// Words on a page, in the size the person chose.
Text {
    property real size: 13
    property bool strong: false
    property bool faint: false

    color: faint ? Tone.faint : Tone.ink
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    font { family: "Inter Variable"; pointSize: size * 0.75 * Tone.text; weight: strong ? Font.DemiBold : Tone.night ? 440 : Font.Normal }
}
