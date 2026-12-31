import QtQuick

// One place in the list at the side of a window. With a tile, its icon is white on a small coloured square.
Press {
    id: row
    property string path
    property string picture // instead of an icon
    property color tile: "transparent"
    property bool chosen: false
    property real spare: 0 // room at the end, for a button there
    property bool small: false // the window is narrow: icons only

    width: parent?.width ?? 146; height: 31
    Slab {
        anchors.fill: parent
        radius: 10
        visible: row.chosen
        high: Tone.plate
        lit: Qt.vector3d(1, 0, 0.6)
    }
    Rectangle { anchors.fill: parent; radius: 10; color: Qt.rgba(1, 1, 1, Look.dim ? 0.14 : 0.38); visible: row.lit && !row.chosen }
    Slab {
        visible: row.tile.a > 0
        x: 9; anchors.verticalCenter: parent.verticalCenter
        width: 20; height: 20
        radius: 6
        high: row.tile
        lit: Qt.vector3d(1, 0.6, 0.7)
        low: Qt.vector4d(4, 6, 4, 0.4)
        Glyph { anchors.centerIn: parent; size: 12; thick: 2.6; path: row.path }
    }
    Glyph { visible: row.tile.a === 0 && row.picture === ""; x: 11; anchors.verticalCenter: parent.verticalCenter; size: 16; thick: 2; color: Tone.glassInk; path: visible ? row.path : "" }
    Image { visible: row.picture !== ""; x: 6; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; fillMode: Image.PreserveAspectFit; source: row.picture.trim(); sourceSize: Qt.size(52, 52) }
    GlassText { visible: !row.small; x: 38; width: row.width - x - 6 - row.spare; height: row.height; text: row.name }
}
