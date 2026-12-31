import GlOS
import QtQuick
import Quickshell.Widgets

// The sheet of a small menu, with its rows in groups. A group: { title, rows }.
// A row: { name, go, and a picture: image, app, path or icon }. tick marks what is chosen, off what cannot be, more that it leads further.
Item {
    id: rows
    property var groups: []
    property real tall: height // the sheet may be a little longer, to end on whole dots
    property int aim: -1
    property real wide: 240
    property bool bare: false // it lies on somebody else's sheet
    readonly property var flat: [].concat(...groups.map(g => g.rows)).filter(r => !r.off)

    width: wide; height: list.height + 16
    onVisibleChanged: if (visible) aim = -1
    Keys.onEscapePressed: Desk.close()
    onGroupsChanged: if (aim >= flat.length) aim = -1
    Keys.onUpPressed: aim = (Math.max(aim, 0) + flat.length - 1) % flat.length
    Keys.onDownPressed: aim = (aim + 1) % flat.length
    Keys.onReturnPressed: if (aim >= 0) flat[aim].go()
    Keys.onEnterPressed: if (aim >= 0) flat[aim].go()

    Sheet { visible: !rows.bare; width: parent.width; height: rows.tall; radius: 20; drop: Qt.vector3d(12, 26, 0.34) }

    Column {
        id: list
        x: 8; y: 8
        width: rows.wide - 16
        Repeater {
            model: rows.groups
            Column {
                id: group
                required property var modelData
                required property int index
                width: list.width
                Rule { visible: group.index > 0; width: parent.width }
                Words { visible: group.modelData.title !== ""; x: 10; width: list.width - 24; height: 24; size: 12.5; weight: Font.Normal; opacity: 0.86; text: group.modelData.title }
                Repeater {
                    model: group.modelData.rows
                    Press {
                        id: row
                        required property var modelData
                        readonly property bool on: enabled && (lit || rows.flat[rows.aim]?.name === modelData.name)
                        readonly property bool two: (modelData.long ?? false) && measure.implicitWidth > words.width
                        enabled: !(modelData.off ?? false)
                        opacity: enabled ? 1 : 0.5
                        width: list.width; height: two ? 48 : 32
                        name: modelData.name
                        Accessible.checked: modelData.tick ?? false
                        activeFocusOnTab: false
                        onEntered: rows.aim = -1
                        onUsed: modelData.go()
                        Slab { anchors.fill: parent; visible: row.on; radius: 12; high: Qt.rgba(1, 1, 1, 0.24); base: Qt.rgba(1, 1, 1, 0.12); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.22) }
                        Image { x: 9; y: 6; width: 20; height: 20; visible: (row.modelData.image ?? "") !== ""; source: visible ? "icons/" + row.modelData.image + ".png" : ""; sourceSize: Qt.size(40, 40) }
                        IconImage { x: 9; y: 6; implicitSize: 20; visible: !!row.modelData.icon; source: row.modelData.icon ?? ""; mipmap: true }
                        AppPicture { x: 9; y: 6; size: 20; visible: !!row.modelData.app; app: row.modelData.app ?? null }
                        Glyph { readonly property bool small: path === Icons.cross; x: 19 - size / 2; y: row.height / 2 - size / 2; size: small ? 12 : 18; thick: small ? 3 : 2.2; visible: !!row.modelData.path; path: row.modelData.path ?? "" }
                        Words { id: words; x: 38; width: row.width - (row.modelData.tick || row.modelData.more ? 74 : 46); height: row.height; size: 13.5; lines: row.two ? 2 : 1; text: row.modelData.name; elide: Text.ElideRight }
                        Text { id: measure; visible: false; text: row.modelData.name; font { family: "Inter Variable"; pointSize: 10.125; weight: Font.Medium + 90 } }
                        Glyph { x: row.width - 25; y: 9; size: 14; thick: 3; visible: row.modelData.more ?? false; path: Icons.next; opacity: 0.8 }
                        Glyph { x: row.width - 26; y: 9; size: 14; thick: 3; visible: row.modelData.tick ?? false; path: Icons.tick }
                    }
                }
            }
        }
    }
}
