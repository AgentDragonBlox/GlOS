import GlOS
import QtQuick

// One icon on the desktop. A click picks it, a double click opens it, and a right click asks what to do with it. It can be
// carried to another place: with the mouse, or with a finger, which asks when it holds still.
Press {
    id: icon
    property url picture
    property bool chosen: false
    signal opened
    signal asked(real x, real y)
    signal dropped(real x, real y) // its middle
    property point home // where it belongs
    property point from
    property point shift: Qt.point(0, 0)
    property bool held: false
    property bool lifted: false // a finger holds it, and has not moved yet
    x: home.x + shift.x; y: home.y + shift.y
    z: held ? 2 : 0
    scale: held || lifted ? 1.08 : 1
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Behavior on x { enabled: !icon.held && icon.ready; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: !icon.held && icon.ready; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    property bool ready: false
    Timer { interval: 600; running: true; onTriggered: icon.ready = true } // at the start everything is simply there

    width: 76; height: 44 + label.implicitHeight
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => { if (mouse.button === Qt.RightButton) asked(mouse.x, mouse.y) }
    pressAndHoldInterval: 500
    property bool finger: false // asked at the press: Qt says of every long press that it was one
    onPressed: mouse => { finger = mouse.source === Qt.MouseEventSynthesizedByQt; from = mapToItem(parent, mouse.x, mouse.y); }
    onPressAndHold: mouse => { if (finger && !held) lifted = true; else mouse.accepted = false }
    onPositionChanged: mouse => {
        if (!(pressedButtons & Qt.LeftButton)) return;
        const p = mapToItem(parent, mouse.x, mouse.y);
        if (!held && Math.abs(p.x - from.x) + Math.abs(p.y - from.y) > (finger ? 14 : 8)) { held = true; lifted = false; used(); }
        if (held) shift = Qt.point(p.x - from.x, p.y - from.y);
    }
    onReleased: mouse => {
        if (lifted) { lifted = false; asked(mouse.x, mouse.y); } // a finger has no right button
        if (!held) return;
        const at = Qt.point(x + width / 2, y + 20);
        held = false;
        dropped(at.x, at.y);
        shift = Qt.point(0, 0);
    }
    onCanceled: { held = lifted = false; shift = Qt.point(0, 0); }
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
