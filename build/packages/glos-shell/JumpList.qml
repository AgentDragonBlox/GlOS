import GlOS
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// A right click on an app of the taskbar: what it can start with, what was open lately, pinning it, and closing it.
MenuWindow {
    id: menu

    readonly property var app: Desk.jump?.app ?? null
    readonly property var windows: (Desk.jump?.windows ?? []).filter(w => Windows.all.includes(w))
    readonly property var groups: {
        if (!app) return [];
        const act = r => Object.assign({}, r, { go: () => { if (r.folders) { Desk.jump = Object.assign({}, Desk.jump, { folders: true }); return; } Desk.close(); r.pin(); } });
        if (Desk.jump.folders) return [{ title: "Put " + app.name + " in", rows: Apps.folderRows(app).map(act) }];
        if (app.folder) return [{ title: "", rows: [{ name: "Open " + app.name, app: app, go: () => Desk.showFolder(app.folder, false, Desk.jump.at) }, { name: "Choose apps and rename", path: Icons.pen, go: () => Desk.showFolder(app.folder, true, Desk.jump.at) }] }, { title: "", rows: Apps.pinRows(app).map(act) }];
        const all = [], entry = app.entry ?? app.ids.map(id => DesktopEntries.byId(id)).find(e => e) ?? null;
        const files = recent.of(app);
        if (files.length) all.push({ title: "Recent", rows: files });
        if (app.name === "Files")
            all.push({ title: "Places", rows: [["Home", ""], ["Documents", "Documents"], ["Downloads", "Downloads"], ["Pictures", "Pictures"], ["Music", "Music"]]
                .map(([name, path]) => ({ name: name, image: "pic-" + (Finder.folders[path] ?? "folder-yellow"), go: () => Apps.openPath(Finder.home + "/" + path, true) })) });
        const tasks = (entry?.actions ?? []).filter(a => !/profile/i.test(a.name)).slice(0, 4).map(a => ({ name: a.name, go: () => { Desk.close(); a.execute(); } }));
        if (tasks.length) all.push({ title: "Tasks", rows: tasks });
        const last = [{ name: windows.length ? "New window" : "Open " + app.name, app: app, go: () => Apps.open(app) }];
        if (tasks.some(t => /new.*window/i.test(t.name)) && windows.length) last.pop();
        if (windows.length) last.push({ name: windows.length > 1 ? "Close all " + windows.length + " windows" : "Close window", path: Icons.cross, go: () => { const old = windows; Desk.close(); old.forEach(w => w.close()); } });
        const near = windows.filter(w => !Windows.isAway(w)), w = near.find(w => w.activated) ?? near[0];
        if (w && Desk.screens.length > 1) last.splice(last.length - 1, 0, { name: "Move to the other screen", path: Icons.screen, go: () => { Desk.close(); Desk.tell(`glos_across("${Windows.address(w)}")`); } });
        const one = near.find(Spaces.shown);
        if (one && windows.length === 1) last.splice(last.length - 1, 0, { name: "Move to a new desktop", path: Icons.desks, go: () => { Desk.close(); Spaces.go("new", one, false); } });
        last.splice(windows.length ? last.length - 1 : last.length, 0, ...Apps.pinRows(app).map(act));
        if (last.length) all.push({ title: "", rows: last });
        return all;
    }

    name: "jump"
    anchors { left: true; bottom: true }
    margins.left: Math.max(-27, Math.round(((Desk.jump?.at ?? 0) - 120 - 39) / 3) * 3)
    margins.bottom: 51 + Desk.rise
    mask: overBar
    implicitWidth: 318
    implicitHeight: Math.ceil((rows.height + 78) / 3) * 3
    firstFocus: rows
    onVisibleChanged: if (visible) recent.reload()

    // What each program says it opened lately, in the list that Linux programs share.
    FileView {
        id: recent
        path: Finder.home + "/.local/share/recently-used.xbel"
        printErrors: false
        property var all: []
        function read(): void {
            all = text().split("</bookmark>").map(part => {
                const file = /href="file:\/\/([^"]+)"/.exec(part), when = /modified="([^"]+)"/.exec(part);
                return file && !file[1].endsWith("/") ? { path: decodeURIComponent(file[1].replace(/&amp;/g, "&").replace(/&apos;/g, "'")), time: Date.parse(when?.[1] ?? "") || 0, by: (part.match(/bookmark:application name="[^"]+" exec="[^"]*/g) ?? []).join(" ").toLowerCase() } : null;
            }).filter(f => f).sort((a, b) => b.time - a.time);
        }
        onLoaded: read()
        function of(app) {
            const names = [app.name, ...app.ids].map(n => n.toLowerCase());
            return all.filter(f => app.name === "Files" || names.some(n => f.by.includes(n))).slice(0, 5).map(f => {
                const name = f.path.split("/").pop();
                return { name: name, image: Finder.kindOf(name, false)[1], go: () => Apps.openPath(f.path, false) };
            });
        }
    }

    MenuRows { id: rows; x: 39; y: 39; groups: menu.groups; tall: menu.implicitHeight - 78 }
}
