import QtQuick

// Dark words, for the light panels.
Text {
    property real size: 14

    color: "#04203a"
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    font { family: "Inter Variable"; pointSize: size * 0.75; weight: Font.Medium }
}
