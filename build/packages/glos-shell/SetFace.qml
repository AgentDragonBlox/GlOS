import QtQuick
import GlOS
import Quickshell.Widgets

// The person's picture, round, with a white edge.
Rectangle {
    id: face
    property bool own: (Settings.all.face ?? "") !== ""
    radius: width / 2
    color: "white"
    ClippingRectangle {
        anchors { fill: parent; margins: Math.max(1.5, parent.width / 26) }
        radius: width / 2
        color: "#7cc4f2"
        Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            source: face.own ? Machine.face : "icons/set-face.png"
            anchors.margins: face.own ? 0 : -parent.width * 0.16
            sourceSize: Qt.size(200, 200)
        }
    }
}
