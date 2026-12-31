import GlOS
import QtQuick

// A page of the Control Centre behind one of its tiles: a way back, a switch, and a list on the light panel.
Item {
    id: page

    property string title
    property bool on
    property string empty // what to say when the list has nothing in it
    property alias model: list.model
    property alias delegate: list.delegate
    property alias count: list.count
    property alias contents: list.contentItem
    signal back
    signal flipped

    Press {
        id: away
        x: 8; y: 10
        width: 34; height: 34
        name: "Back"
        onUsed: page.back()
        Slab { anchors.fill: parent; visible: away.lit; high: Qt.rgba(1, 1, 1, 0.18) }
        Glyph { anchors.centerIn: parent; path: Icons.back; size: 18 }
    }
    Words { x: 46; y: 10; height: 34; size: 15; weight: Font.DemiBold; text: page.title }
    Press {
        x: page.width - 62; y: 14
        width: 47; height: 26
        name: page.title + (page.on ? ", on" : ", off")
        onUsed: page.flipped()
        Slab {
            anchors.fill: parent
            glossy: page.on
            high: page.on ? "#6fd6ff" : Look.black ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 16 / 255, 40 / 255, 0.36)
            upper: page.on ? "#1d8fe6" : high; lower: page.on ? "#0e74cb" : high; base: page.on ? "#3fb4f2" : high
            dent: page.on ? Qt.vector3d(0, 0, 0) : Qt.vector3d(1, 3, 0.4)
            ring: Qt.vector2d(0.8, 0.25)
        }
        Slab {
            x: page.on ? 23 : 3; y: 3
            width: 21; height: 20
            high: "white"; base: "#d9eefc"; drop: Qt.vector3d(1, 4, 0.4)
            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
    }
    Pane {
        x: 8; y: 52
        width: page.width - 16; height: page.height - 60
        ListView {
            id: list
            anchors { fill: parent; margins: 6 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
        }
        Ink {
            anchors { fill: parent; margins: 24 }
            visible: list.count === 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: page.empty
        }
    }
}
