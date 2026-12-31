import GlOS
import QtQuick

SetPage {
    id: page
    title: "Desktop"
    help: "Wallpaper, gadgets and windows."
    readonly property string own: Settings.all.wallpaper ?? ""
    Rectangle {
        width: parent.width; height: 128
        radius: 13
        color: Tone.card
        SetPicture { x: 10; y: 10; width: 192; height: 108; source: page.own ? Settings.file(page.own) : Look.night ? "night.jpg" : "day.jpg" }
        Column {
            x: 218; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 14
            PageText { width: parent.width; strong: true; wrapMode: Text.NoWrap; elide: Text.ElideMiddle; text: page.own ? page.own.split("/").pop().replace(/\.\w+$/, "") : "Lake and hills" }
            PageText { width: parent.width; bottomPadding: 9; faint: true; text: page.own ? "From your pictures." : "Bright by day, dark at night." }
            PageButton { name: "Change wallpaper"; onUsed: photos.open = true }
        }
    }
    SetGroup {
        SetRow { name: "Tile windows"; help: "New windows arrange themselves side by side."; Flip { name: "Tile windows"; on: Machine.tiled; onUsed: Machine.tileWindows(!on) } }
    }
    SetGroup {
        SetRow { name: "Trash on the desktop"; help: "It is always in Files too."; Flip { name: "Trash on the desktop"; on: Settings.all.deskTrash ?? true; onUsed: Settings.set("deskTrash", !on) } }
    }
    SetGroup {
        title: "Gadgets"
        Repeater {
            model: Shelf.own
            SetRow {
                required property var modelData
                name: modelData.name
                Flip { name: modelData.name; on: Shelf.has(modelData.kind); onUsed: on ? Shelf.remove(modelData.kind) : Shelf.add(modelData.kind, null) }
            }
        }
    }
    PageText { x: 14; width: parent.width - 28; faint: true; text: "You can also right-click the desktop. Drag a gadget to move it, or pull its corner to resize it." }
    SetGroup {
        SetRow { name: "Taskbar"; Choice { name: "Taskbar"; options: [{ value: false, name: "Always shown" }, { value: true, name: "Hides itself" }]; value: Settings.all.barHides ?? false; onPicked: v => Settings.set("barHides", v) } }
        SetRow { name: "Small window pictures"; help: "Appear when you point at an open app."; Flip { name: "Small window pictures"; on: Settings.all.peek ?? true; onUsed: Settings.set("peek", !on) } }
    }
    SetPhotos {
        id: photos
        page: page
        title: "Wallpaper"
        value: page.own
        first: [{ name: "Lake and hills", label: "Lake and hills", value: "", show: Look.night ? "night.jpg" : "day.jpg" }]
        onPicked: value => Settings.set("wallpaper", value)
    }
}
