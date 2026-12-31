import GlOS
import QtQuick

// An app folder, opened. The pen gives it another name and other apps.
MenuWindow {
    id: menu

    readonly property var folder: Apps.folders.find(f => f.folder === Desk.folder?.id) ?? null
    readonly property var inside: folder?.inside ?? []
    property bool editing: false
    readonly property int rows: Math.max(1, Math.min(3, Math.ceil(inside.length / 4)))
    readonly property int wide: 342
    readonly property int tall: editing ? 405 : 78 + rows * 90
    function thirds(n: real): int { return Math.round(n / 3) * 3 }
    function edit(): void { editing = true; name.text = folder.name; name.forceActiveFocus(); name.selectAll(); list.positionViewAtBeginning() }
    function done(): void { if (!editing) return; Apps.nameFolder(folder, name.text); editing = false; keys.forceActiveFocus() }

    name: "folder"
    anchors { left: true; bottom: true }
    margins.left: Math.max(18, Math.min(thirds((Desk.folder?.x ?? 0) - wide / 2), thirds(Shelf.wide - wide - 18))) - 39
    // On the bar, or in the middle of the tile on the desktop, but always whole on the screen.
    margins.bottom: Desk.folder?.y === undefined ? 51 + Desk.rise : Math.max(51 + Desk.rise, Math.min(thirds(Shelf.high - Desk.folder.y - tall / 2), thirds(Shelf.high - tall - 18)) - 39)
    implicitWidth: wide + 78
    implicitHeight: tall + 78
    mask: overBar
    firstFocus: keys
    onVisibleChanged: { if (visible && Desk.folder.edit) edit(); else if (!visible) done() }
    onFolderChanged: if (!folder && visible) Desk.close()

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: menu.editing ? menu.done() : Desk.close()
    }

    TipGlass { // clear, like the taskbar, and it follows the glass chosen in Settings
        x: 39; y: 39
        width: menu.wide; height: menu.tall
        radius: 28

        Press {
            id: title
            visible: !menu.editing
            x: 52; y: 12; width: parent.width - 104; height: 40
            name: "Rename " + (menu.folder?.name ?? "")
            activeFocusOnTab: false
            onUsed: menu.edit()
            Words { anchors.fill: parent; align: Text.AlignHCenter; size: 17; weight: Font.DemiBold; elide: Text.ElideRight; text: menu.folder?.name ?? "" }
        }
        Slab {
            visible: menu.editing
            x: 16; y: 14; width: parent.width - 72; height: 36
            high: Qt.rgba(1, 1, 1, 0.86); dent: Qt.vector3d(1, 3, 0.32)
            TextInput {
                id: name
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                maximumLength: 40
                color: "#04203a"; selectionColor: "#2f8fe0"; selectedTextColor: "white"
                font { family: "Inter Variable"; pointSize: 11.25; weight: Font.DemiBold }
                Accessible.name: "Name of the folder"
                onAccepted: menu.done()
                onActiveFocusChanged: Desk.writing = activeFocus // the keyboard on the screen comes for it too
                Keys.onEscapePressed: menu.done()
            }
        }
        Press {
            id: pen
            x: parent.width - 48; y: 16; width: 32; height: 32
            name: menu.editing ? "Done" : "Choose apps and rename"
            onUsed: menu.editing ? menu.done() : menu.edit()
            Slab {
                anchors.fill: parent
                glossy: menu.editing
                high: menu.editing ? (pen.lit ? "#46a1ec" : "#2f8fe0") : Qt.rgba(1, 1, 1, pen.lit ? 0.30 : 0.16)
                upper: menu.editing ? "#1470c4" : high; lower: menu.editing ? "#0a5fb0" : high; base: menu.editing ? "#1c80d2" : high
                lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.22)
            }
            Glyph { anchors.centerIn: parent; size: menu.editing ? 16 : 15; thick: menu.editing ? 3 : 2.2; path: menu.editing ? Icons.tick : Icons.pen }
        }

        // ---- The apps in it.
        GridView {
            id: grid
            visible: !menu.editing
            x: 12; y: 63; width: parent.width - 24; height: menu.rows * 90
            cellWidth: width / 4; cellHeight: 90
            clip: contentHeight > height
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: menu.inside
            delegate: Press {
                id: one
                required property var modelData
                width: grid.cellWidth; height: 90
                name: modelData.name
                onUsed: Apps.open(modelData)
                Slab { anchors { fill: parent; margins: 3 } visible: one.lit; radius: 18; high: Qt.rgba(1, 1, 1, one.pressed ? 0.10 : 0.20); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.22) }
                AppPicture { anchors.horizontalCenter: parent.horizontalCenter; y: 12; size: 44; app: one.modelData; scale: one.pressed ? 0.94 : 1; Behavior on scale { NumberAnimation { duration: 120 } } }
                Words { x: 5; y: 62; width: parent.width - 10; height: 18; size: 12; align: Text.AlignHCenter; elide: Text.ElideRight; text: one.name }
            }
            Rectangle { visible: grid.interactive; x: grid.width + 4; width: 3; radius: 1.5; y: grid.contentY + grid.visibleArea.yPosition * grid.height; height: grid.visibleArea.heightRatio * grid.height; color: Qt.rgba(1, 1, 1, 0.5) }
        }
        Column {
            visible: !menu.editing && !menu.inside.length
            anchors.horizontalCenter: parent.horizontalCenter
            y: 72
            spacing: 10
            Words { anchors.horizontalCenter: parent.horizontalCenter; size: 13.5; text: "No apps in it yet" }
            BlueButton { anchors.horizontalCenter: parent.horizontalCenter; width: 130; height: 32; name: "Choose apps"; onUsed: menu.edit() }
        }

        // ---- What belongs in it.
        ListView {
            id: list
            visible: menu.editing
            x: 8; y: 63; width: parent.width - 16; height: 252
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: menu.editing ? Apps.all : []
            delegate: Press {
                id: row
                required property var modelData
                readonly property bool on: menu.folder?.keys.includes(modelData.key) ?? false
                width: list.width; height: 36
                name: modelData.name
                Accessible.checked: on
                onUsed: Apps.sort(menu.folder, modelData, !on)
                Slab { anchors { fill: parent; rightMargin: 8 } visible: row.lit; radius: 13; high: Qt.rgba(1, 1, 1, 0.20); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.22) }
                AppPicture { x: 10; y: 6; size: 24; app: row.modelData }
                Words { x: 46; width: parent.width - 96; height: parent.height; size: 13.5; elide: Text.ElideRight; text: row.name }
                Slab {
                    x: parent.width - 40; y: 8; width: 20; height: 20; radius: 7
                    glossy: row.on
                    high: row.on ? "#2f8fe0" : Qt.rgba(1, 1, 1, 0.14); upper: row.on ? "#1470c4" : high; lower: row.on ? "#0a5fb0" : high; base: row.on ? "#1c80d2" : high
                    ring: Qt.vector2d(1, 0.45)
                    Glyph { visible: row.on; anchors.centerIn: parent; size: 13; thick: 3.4; path: Icons.tick }
                }
            }
            Rectangle { visible: list.contentHeight > list.height; x: list.width - 4; width: 3; radius: 1.5; y: list.contentY + list.visibleArea.yPosition * list.height; height: list.visibleArea.heightRatio * list.height; color: Qt.rgba(1, 1, 1, 0.5) }
        }
        Rule { visible: menu.editing; x: 16; y: 319; width: parent.width - 32 }
        component Foot: Press {
            id: foot
            property string path
            property bool tick: false
            visible: menu.editing
            x: 8; width: menu.wide - 16; height: 36
            Slab { anchors.fill: parent; visible: foot.lit; radius: 13; high: Qt.rgba(1, 1, 1, 0.20); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.22) }
            Glyph { x: 13; y: 9; size: 18; path: foot.path }
            Words { x: 46; height: parent.height; size: 13.5; text: foot.name }
            Glyph { visible: foot.tick; x: parent.width - 37; y: 11; size: 14; thick: 3; path: Icons.tick }
        }
        Foot { y: 325; name: "Show on desktop"; path: Icons.screen; tick: Shelf.has("folder-" + menu.folder?.folder); onUsed: Apps.lay(menu.folder, !tick) }
        Foot { y: 361; name: "Remove folder, keep apps"; path: Icons.bin; onUsed: { menu.editing = false; Apps.dropFolder(menu.folder) } }
    }
}
