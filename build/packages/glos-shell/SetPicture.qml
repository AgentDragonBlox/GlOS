import GlOS
import QtQuick
import Quickshell.Widgets

// A photo with round corners.
Item {
    id: photo
    property string source
    property string label
    property bool chosen: false
    ClippingRectangle {
        anchors.fill: parent
        radius: 9
        color: Tone.card
        Image { anchors.fill: parent; asynchronous: true; fillMode: Image.PreserveAspectCrop; source: photo.source; sourceSize: Qt.size(480, 0) }
        Rectangle {
            visible: photo.label !== ""
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 24
            color: Qt.rgba(0, 20 / 255, 50 / 255, 0.5)
            PageText { anchors.centerIn: parent; color: "white"; size: 12; text: photo.label }
        }
    }
    Rectangle { anchors { fill: parent; margins: -3 } radius: 12; color: "transparent"; border { width: 2; color: "#2f9fe8" } visible: photo.chosen }
}
