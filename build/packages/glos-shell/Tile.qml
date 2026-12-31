import GlOS
import QtQuick

// A switch of the Control Centre: its name, and how it stands now.
// With 'more' it has an arrow at its end that opens the list behind it.
Item {
    id: tile

    property string name
    property string now
    property string path
    property bool on: false
    property bool more: false
    signal flipped
    signal opened

    height: 48

    Slab {
        anchors.fill: parent
        radius: 16
        high: tile.on ? Qt.rgba(1, 1, 1, Look.blue ? (Look.night ? 0.13 : 0.05) : 0.15) : Look.black ? Qt.rgba(1, 1, 1, 0.045) : Look.blue ? Qt.rgba(0, 28 / 255, 74 / 255, 0.24) : Qt.rgba(0, 16 / 255, 36 / 255, 0.20)
        lit: tile.on ? Qt.vector3d(1, 0.7, 0.60) : Qt.vector3d(0, 0, 0)
        ring: Qt.vector2d(0.8, tile.on ? 0.22 : 0.07)
        dent: tile.on ? Qt.vector3d(0, 0, 0) : Qt.vector3d(1, 3, 0.32)
    }
    Slab {
        anchors.fill: parent
        radius: 16
        visible: press.lit || arrow.lit
        high: Qt.rgba(1, 1, 1, press.pressed ? 0.05 : 0.10)
    }
    Disc { x: 9; y: 9; on: tile.on; path: tile.path }
    Words { x: 48; y: 8; width: tile.width - (tile.more ? 68 : 52); height: 16; size: 12.5; weight: Font.DemiBold; text: tile.name; elide: Text.ElideRight }
    Words { x: 48; y: 24; width: tile.width - (tile.more ? 68 : 52); height: 16; size: 12; weight: Font.Normal; text: tile.now; elide: Text.ElideRight }

    Press {
        id: press
        width: tile.width - (tile.more ? 26 : 0); height: tile.height
        name: tile.name + ", " + tile.now
        onUsed: tile.flipped()
    }
    Press {
        id: arrow
        visible: tile.more
        x: tile.width - 26; width: 26; height: tile.height
        name: "Choose " + tile.name
        onUsed: tile.opened()
        Glyph { anchors.centerIn: parent; anchors.horizontalCenterOffset: -2; size: 13; thick: 3; path: Icons.next; opacity: arrow.lit ? 1 : 0.7 }
    }
}
