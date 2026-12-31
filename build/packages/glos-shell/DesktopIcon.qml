import GlOS
import QtQuick

// One icon on the desktop. A click picks it, a double click opens it, and a right click asks what to do with it.
Press {
    id: icon
    property url picture
    property bool chosen: false
    signal opened
    signal asked(real x, real y)

    width: 76; height: 44 + label.implicitHeight
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => { if (mouse.button === Qt.RightButton) asked(mouse.x, mouse.y) }
    pressAndHoldInterval: 500
    property bool finger: false // asked at the press: Qt says of every long press that it was one
    onPressed: mouse => finger = mouse.source === Qt.MouseEventSynthesizedByQt
    onPressAndHold: mouse => { if (finger) asked(mouse.x, mouse.y); else mouse.accepted = false } // a finger has no right button
    onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) opened() }
    Keys.onReturnPressed: opened()
    Slab {
        anchors { fill: parent; margins: -6 }
        visible: icon.lit || icon.chosen
        radius: 12
        high: Qt.rgba(1, 1, 1, icon.chosen ? 0.22 : 0.10)
        lit: Qt.vector3d(1, 0.6, 0.45); ring: Qt.vector2d(0.8, 0.22)
    }
    Image {
        x: 12; y: -4
        width: 52; height: 46
        fillMode: Image.PreserveAspectFit
        source: icon.picture
        sourceSize: Qt.size(Math.round(52 * Screen.devicePixelRatio), Math.round(52 * Screen.devicePixelRatio))
    }
    Words {
        id: label
        x: -4; y: 44
        width: 84; height: implicitHeight
        strength: 0.95
        align: Text.AlignHCenter; size: 12.5
        lines: 2; elide: Text.ElideRight
        text: icon.name
    }
}
