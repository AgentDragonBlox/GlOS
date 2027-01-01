import GlOS
import Qt.labs.folderlistmodel
import QtQuick
import Quickshell
import Quickshell.Io

// What lies in the Desktop folder, down the left side until somebody puts it elsewhere. A double click opens it.
Item {
    id: icons
    property string chosen: ""
    readonly property string place: Quickshell.env("HOME") + "/Desktop/"
    function ask(icon: Item, x: real, y: real, what: var): void { const p = icon.mapToItem(icons, x, y); Desk.askAt(p.x, p.y, "", what) }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => { icons.chosen = ""; if (mouse.button === Qt.RightButton) Desk.askAt(mouse.x, mouse.y, "", null) }
        pressAndHoldInterval: 500
        property bool finger: false // asked at the press: Qt says of every long press that it was one
        onPressed: mouse => finger = mouse.source === Qt.MouseEventSynthesizedByQt
        onPressAndHold: mouse => { if (finger) Desk.askAt(mouse.x, mouse.y, "", null); else mouse.accepted = false } // a finger has no right button
    }
    FolderListModel {
        id: folder
        folder: "file://" + Quickshell.env("HOME") + "/Desktop"
        showDirsFirst: true
    }
    // What was thrown away. The folder has to be there to be watched.
    FolderListModel { id: trash; showHidden: true; showOnlyReadable: false }
    Process {
        running: true
        command: ["mkdir", "-p", "-m", "700", Quickshell.env("HOME") + "/.local/share/Trash/files"]
        onExited: trash.folder = "file://" + Quickshell.env("HOME") + "/.local/share/Trash/files"
    }

    // Which are only shortcuts to something elsewhere.
    property var links: []
    Process { id: tell; running: true; command: ["find", icons.place, "-maxdepth", "1", "-type", "l", "-printf", "%f\\n"]; stdout: StdioCollector { onStreamFinished: icons.links = text.split("\n") } }
    onAllChanged: tell.running = true

    // ---- Places. Each icon has one of its own; those that were never moved fill up the free ones from the top left.
    readonly property int wide: 96
    readonly property int tall: 94
    readonly property int rows: Math.max(1, Math.floor((height - 140) / tall))
    readonly property int columns: Math.max(1, Math.floor((width - 24) / wide))
    readonly property var all: {
        const list = Settings.all.deskTrash ?? true ? ["trash:"] : [];
        for (let i = 0, n = folder.status === FolderListModel.Ready ? folder.count : folder.count; i < n; ++i) list.push(folder.get(i, "fileName"));
        return list;
    }
    readonly property var lay: {
        const kept = Settings.all.deskSpots ?? {}, out = {}, taken = {};
        for (const name of all) {
            const [c, r] = kept[name] ?? [-1, -1];
            if (c >= 0 && r >= 0 && c < columns && r < rows && !taken[c + " " + r]) { out[name] = [c, r]; taken[c + " " + r] = true; }
        }
        let next = 0;
        for (const name of all) {
            if (out[name]) continue;
            while (taken[Math.floor(next / rows) + " " + next % rows]) ++next;
            out[name] = [Math.floor(next / rows), next % rows];
            ++next;
        }
        return out;
    }
    function spot(name: string): point { const [c, r] = lay[name] ?? [0, 0]; return Qt.point(24 + c * wide, 30 + r * tall) }
    // The free place next to a point, for name or for something new.
    function near(x: real, y: real, name: string, besides = []): var {
        const taken = {};
        for (const other in lay) if (other !== name) taken[lay[other].join(" ")] = true;
        for (const [c, r] of besides) taken[c + " " + r] = true;
        let best = null, far = 1e12;
        for (let c = 0; c < columns; ++c) for (let r = 0; r < rows; ++r) {
            const d = (24 + c * wide + 38 - x) ** 2 + (30 + r * tall + 20 - y) ** 2;
            if (d < far && !taken[c + " " + r]) { best = [c, r]; far = d; }
        }
        return best;
    }
    function put(spots: var): void { const next = Object.assign({}, lay, spots); Settings.set("deskSpots", next); } // all of them, so the others stay
    function drop(name: string, x: real, y: real): void {
        const over = all.find(n => n !== name && lay[n] && Math.abs(spot(n).x + 38 - x) < 34 && Math.abs(spot(n).y + 20 - y) < 30);
        if (over === "trash:") { Apps.throwAway(place + name, name.replace(/\.desktop$/, "")); return; }
        const to = near(x, y, name);
        if (to) put({ [name]: to });
    }
    // Something dragged here from Files becomes a shortcut. The file stays where it is.
    DropArea {
        id: guest
        anchors.fill: parent
        keys: ["text/uri-list"]
        property var to: null
        onPositionChanged: drag => to = icons.near(drag.x, drag.y, "")
        onExited: to = null
        onDropped: drop => {
            const files = drop.urls.map(u => u.toString()).filter(u => u.startsWith("file://")).map(u => decodeURIComponent(u.slice(7)));
            to = null;
            if (!files.length) return;
            drop.accept(Qt.CopyAction);
            maker.at = Qt.point(drop.x, drop.y);
            maker.exec(["/usr/lib/glos/glos-shortcut", ...files]);
        }
    }
    Process {
        id: maker
        property point at
        stdout: StdioCollector {
            onStreamFinished: {
                const spots = {}, used = [];
                for (const name of text.split("\n").filter(n => n)) { const to = icons.near(maker.at.x, maker.at.y, name, used); if (to) { spots[name] = to; used.push(to); } }
                if (used.length) icons.put(spots);
            }
        }
    }
    property Item carried: null
    Slab { // where it will lie
        readonly property var to: guest.to ?? (icons.carried?.held ? icons.near(icons.carried.x + 38, icons.carried.y + 20, icons.carried.key) : null)
        visible: to !== null
        x: 18 + (to?.[0] ?? 0) * icons.wide; y: 24 + (to?.[1] ?? 0) * icons.tall
        width: 88; height: 86; radius: 12
        high: Qt.rgba(1, 1, 1, 0.10); lit: Qt.vector3d(1, 0.6, 0.45); ring: Qt.vector2d(0.8, 0.22)
    }
    Item {
        anchors.fill: parent
        DesktopIcon {
            id: bin
            property string key: "trash:"
            home: icons.spot(key)
            onHeldChanged: if (held) icons.carried = bin
            onDropped: (x, y) => icons.drop(key, x, y)
            visible: Settings.all.deskTrash ?? true
            readonly property bool full: trash.folder.toString().endsWith("/Trash/files") && trash.count > 0
            name: "Trash"
            picture: full ? "icons/pic-bin-full.png" : "icons/pic-bin.png"
            chosen: icons.chosen === "trash:"
            onUsed: icons.chosen = "trash:"
            onOpened: Apps.openPath("trash:", true)
            onAsked: (x, y) => icons.ask(bin, x, y, { trash: true, full: full })
        }
        Repeater {
            model: folder
            DesktopIcon {
                id: icon
                required property string fileName
                required property bool fileIsDir
                property string key: fileName
                home: icons.spot(key)
                onHeldChanged: if (held) icons.carried = icon
                onDropped: (x, y) => icons.drop(key, x, y)
                // A shortcut shows the name and picture of what it opens.
                readonly property bool link: !fileIsDir && fileName.endsWith(".desktop")
                readonly property string entry: (/\[Desktop Entry\]([^]*?)(\n\[|$)/.exec(sheet.words) ?? ["", ""])[1]
                readonly property string sign: /^Icon=(.+)$/m.exec(entry)?.[1].trim() ?? ""
                name: /^Name=(.+)$/m.exec(entry)?.[1].trim() ?? fileName.replace(/\.desktop$/, "")
                picture: !link ? "icons/" + Finder.kindOf(fileName, fileIsDir)[1] + ".png" : sign.startsWith("/") ? Settings.file(sign) : Apps.picture({ theme: sign })
                chosen: icons.chosen === fileName
                FileView { id: sheet; property string words: loaded ? text() : ""; path: icon.link ? icons.place + icon.fileName : ""; printErrors: false; watchChanges: true; onFileChanged: reload() }
                onUsed: icons.chosen = fileName
                onOpened: Apps.openPath(icons.place + fileName, fileIsDir)
                // Apps name their shortcut after themselves, which tells what there is to uninstall.
                onAsked: (x, y) => icons.ask(icon, x, y, { name: name, path: icons.place + fileName, folder: fileIsDir, link: link || icons.links.includes(fileName), app: link && DesktopEntries.applications.values.some(e => e.id === fileName.slice(0, -8)) ? fileName.slice(0, -8) : "" })
            }
        }
    }
}
