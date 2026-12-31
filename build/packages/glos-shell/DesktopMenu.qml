import GlOS
import QtQuick

// A right click on the desktop, on one of its icons, or on one of its gadgets.
MenuWindow {
    id: menu
    readonly property var at: Desk.spot
    readonly property string kind: at?.gadget ?? ""
    readonly property var groups: {
        if (!at) return [];
        if (kind) {
            const now = Shelf.now(kind), all = [{ title: Shelf.about(kind).name, rows: Shelf.sizes.map(s => ({ name: s.name, tick: !!now && Math.abs(now.size - s.size) < 0.02, go: () => { Shelf.resize(kind, s.size); Desk.close(); } })) }];
            if (kind === "weather") all.push({ title: "", rows: [{ name: "Change town", path: Icons.pen, go: () => { Desk.close(); Shelf.pressed("weather", Qt.point(77, 77)); } }] });
            const folder = Shelf.about(kind).folder;
            if (folder) return [...all, { title: "", rows: [{ name: "Choose apps and rename", path: Icons.pen, go: () => Desk.showFolder(folder.folder, true) },
                { name: "Hide from desktop", path: Icons.cross, go: () => { Desk.close(); Apps.lay(folder, false); } }, { name: "Remove folder, keep apps", path: Icons.bin, go: () => { Desk.close(); Apps.dropFolder(folder); } }] }];
            all.push({ title: "", rows: [{ name: "Remove", path: Icons.cross, go: () => { const old = kind; Desk.close(); Shelf.remove(old); } }] });
            return all;
        }
        const icon = at.icon;
        if (icon?.trash) return [
            { title: "", rows: [{ name: "Open", path: Icons.ahead, go: () => Apps.openPath("trash:", true) }, ...(icon.full ? [{ name: "Empty the trash", path: Icons.bin, go: () => Apps.emptyTrash() }] : [])] },
            { title: "", rows: [{ name: "Hide from desktop", path: Icons.cross, go: () => { Desk.close(); Settings.set("deskTrash", false); } }] }
        ];
        if (icon) return [
            { title: "", rows: [{ name: "Open", path: Icons.ahead, go: () => Apps.openPath(icon.path, icon.folder) }] },
            { title: "", rows: [{ name: icon.link ? "Remove from desktop" : "Move to trash", path: icon.link ? Icons.cross : Icons.bin, go: () => { Desk.close(); Apps.throwAway(icon.path, icon.name); } },
                ...(icon.app ? [{ name: "Uninstall " + icon.name, path: Icons.bin, go: () => Apps.uninstall(icon.app) }] : [])] }
        ];
        return [
            { title: "Gadgets", rows: Shelf.own.map(k => ({ name: k.name, path: k.path, tick: Shelf.has(k.kind), go: () => { const spot = Desk.visiting ? null : at; Desk.close(); if (Shelf.has(k.kind)) Shelf.remove(k.kind); else Shelf.add(k.kind, spot); } })) },
            ...(Desk.visiting ? [] : [{ title: "", rows: [{ name: "New app folder", path: Icons.grid, go: () => { const spot = at; Desk.close(); Apps.newFolder(null, Qt.point(spot.x, spot.y)); } }] }]),
            { title: "", rows: [{ name: "Change wallpaper", path: Icons.picture, go: () => Apps.settings("Desktop") }, { name: "Screen size", path: Icons.screen, go: () => Apps.settings("Display") }] }
        ];
    }

    name: "menu"
    anchors { left: true; top: true }
    // Beside the pointer, on the side that has room.
    margins.left: Math.round(((at?.x ?? 0) + 250 > Desk.wide ? at.x - 242 : (at?.x ?? 0) + 2) / 3) * 3 - 39
    margins.top: Math.round(Math.max(8, Math.min((at?.y ?? 0) + 2, Desk.high - 84 - rows.height)) / 3) * 3 - 39
    implicitWidth: 318
    implicitHeight: Math.ceil((rows.height + 78) / 3) * 3
    firstFocus: rows

    MenuRows { id: rows; x: 39; y: 39; groups: menu.groups; tall: menu.implicitHeight - 78 }
}
