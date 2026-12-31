import QtQuick

// The slim mark at the edge of a page that shows where you are, and can be dragged.
Rectangle {
    id: mark
    required property var view // a Flickable, or anything that scrolls like one
    readonly property real share: view.height / Math.max(1, view.contentHeight)
    visible: share < 0.999
    anchors { right: parent.right; rightMargin: 3 }
    width: grab.containsMouse || grab.pressed ? 8 : 5
    radius: width / 2
    height: Math.max(28, view.height * share - 8)
    y: 4 + (view.height - height - 8) * Math.max(0, Math.min(1, view.contentY / Math.max(1, view.contentHeight - view.height)))
    color: Qt.rgba(90 / 255, 140 / 255, 180 / 255, grab.pressed ? 0.8 : 0.5)
    MouseArea {
        id: grab
        anchors { fill: parent; margins: -3 }
        hoverEnabled: true
        preventStealing: true
        property real from
        onPressed: mouse => from = mouse.y
        onPositionChanged: mouse => { if (pressed) mark.view.contentY = Math.max(0, Math.min(mark.view.contentHeight - mark.view.height, mark.view.contentY + (mouse.y - from) * mark.view.contentHeight / mark.view.height)) }
    }
}
