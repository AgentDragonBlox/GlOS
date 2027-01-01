import GlOS
import QtQuick

// A switch of the Control Centre: a ball of glass with its name under it.
Press {
    id: bubble
    property string title
    property string kind
    property bool on: false
    width: 74; height: 78
    name: title + (on ? ", on" : ", off")
    Ball {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 54; height: 54
        on: bubble.on; kind: bubble.kind; bright: bubble.lit
        scale: bubble.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
    }
    Words { anchors.horizontalCenter: parent.horizontalCenter; y: 60; height: 16; size: 11.5; weight: Font.DemiBold; text: bubble.title }
}
