import GlOS
import QtCore
import QtQuick
import QtQuick.Effects

// Files: one row on top, places at the left, and what you picked at the bottom.
AppWindow {
    id: win

    title: picking ? wanted.title || "Choose a file" : place(at) + " \u2013 Files"
    width: 744; height: 459
    minimumWidth: 480; minimumHeight: 330
    visible: true
    paper: true
    readonly property bool slim: width < 600
    readonly property bool low: height < 420
    readonly property var chosen: folder.picked
    readonly property bool told: picking || ((Settings.all.fileBar ?? true) && !page && (sel !== null || Mover.busy))
    paneLeft: slim ? 57 : 174
    paneTop: tabs.length > 1 ? 85 : 52
    paneBottom: told ? (low ? 46 : 58) : 10

    // ---- Choosing for another app. wanted: { does: "open", "folder" or "save", many, title, button, folder, name, filters, filter }.
    property var wanted: null
    readonly property bool picking: wanted !== null
    readonly property bool saving: wanted?.does === "save"
    readonly property bool picksFolder: wanted?.does === "folder"
    property int sieve: wanted?.filter ?? 0
    readonly property var looks: picksFolder ? ["/"] : wanted?.filters?.[sieve]?.looks ?? []
    property bool settled: false
    signal answered(paths: var, filter: int)
    function answer(paths: var): void { if (settled) return; settled = true; if (paths.length && !page) Settings.set("pickAt", at); answered(paths, sieve) }
    readonly property bool ready: saving ? nameField.text.trim() !== "" && writable : picksFolder ? chosen.length ? wanted.many || chosen.length === 1 : !page && !folder.problem : chosen.length === 1 || (wanted?.many === true && chosen.some(p => !folder.isFolder(p)))
    function settle(): void { // the blue button
        if (!ready) return;
        if (picksFolder) { answer(chosen.length ? chosen : [at]); return; }
        if (!saving) { const files = chosen.filter(p => !folder.isFolder(p)); files.length ? answer(files) : go(chosen[0]); return; }
        let name = nameField.text.trim();
        const end = looks.map(l => /^\*(\.[\w.]+)$/.exec(l)?.[1]).filter(e => e);
        if (end.length && !/\.\w+$/.test(name)) name += end[0];
        const wrong = Mover.nameProblem(name), path = (at === "/" ? "" : at) + "/" + name;
        if (wrong) { say(wrong); return; }
        if (folder.isFolder(path)) { go(path); return; }
        if (!folder.isThere(path)) { answer([path]); return; }
        ask.show("\u201c" + name + "\u201d is there already", "Saving puts the new one in its place.", [{ name: "Replace", go: () => answer([path]) }, { name: "Cancel", blue: true }]);
    }
    onClosing: if (picking) answer([])
    onSelChanged: if (saving && sel && !sel.many && !sel.folder) nameField.text = sel.name

    // ---- Where we are. Each tab has its own way back.
    readonly property string home: folderOf(StandardPaths.HomeLocation)
    function folderOf(which: int): string { return Mover.paths([StandardPaths.writableLocation(which)])[0] ?? "" }
    property var tabs: [{ at: home, past: [], next: [] }]
    property int tab: 0
    readonly property string at: tabs[tab].at
    readonly property bool computer: at === "computer:"
    readonly property bool network: at === "network:"
    readonly property bool page: computer || network // not a folder
    // Folders of other computers and phones lie here once they are open.
    function afar(path: string): string { return /^\/run\/user\/\d+\/(gvfs\/[^\/]+|[0-9a-f_-]{16,})/.exec(path)?.[0] ?? "" }
    function placeAfar(path: string): string {
        const kept = (Settings.all.netPlaces ?? []).find(k => k.path === path);
        if (kept) return kept.name;
        const on = /server=([^,]+).*share=([^,]+)/.exec(path), host = /host=([^,]+)/.exec(path);
        return on ? decodeURIComponent(on[2]) + " on " + on[1] : host ? host[1] : "Phone";
    }
    readonly property bool trash: at === "trash:"
    function change(what: var): void { tabs = tabs.map((t, n) => n === tab ? Object.assign({}, t, what) : t) }
    function go(path: string): void {
        if (!path || path === at) return;
        if (!["computer:", "network:"].includes(path) && !folder.isFolder(path)) return;
        change({ at: path, past: [...tabs[tab].past, at], next: [] });
    }
    function back(): void { const t = tabs[tab]; if (t.past.length) change({ at: t.past[t.past.length - 1], past: t.past.slice(0, -1), next: [t.at, ...t.next] }) }
    function ahead(): void { const t = tabs[tab]; if (t.next.length) change({ at: t.next[0], past: [...t.past, t.at], next: t.next.slice(1) }) }
    function up(): void {
        if (trash || Computer.disks.some(d => d.path === at)) go("computer:");
        else if (afar(at) === at) go("network:");
        else if (!page) { const from = at; go(at.split("/").slice(0, -1).join("/") || "/"); folder.show([from]); }
    }
    function newTab(path: string): void { tabs = [...tabs, { at: path, past: [], next: [] }]; tab = tabs.length - 1 }
    function shutTab(n: int): void {
        if (tabs.length < 2) { win.close(); return; }
        const now = Math.max(0, tab - (n <= tab && tab > 0 ? 1 : 0));
        if (now !== tab) tab = now;
        tabs = tabs.filter((t, m) => m !== n);
    }
    // "page" would not know yet.
    onAtChanged: { look.shut(); naming = ""; search.text = ""; if (!["computer:", "network:"].includes(at)) folder.path = at; else folder.pickNone(); view.contentY = 0; desk.forceActiveFocus() }
    function place(path: string): string {
        if (path === "computer:") return "This computer";
        if (path === "network:") return "Network";
        if (path === "trash:") return "Trash";
        if (path === home) return "Home";
        if (path && afar(path) === path) return placeAfar(path);
        const disk = Computer.disks.find(d => d.path === path);
        return disk ? disk.name : path.split("/").pop() || "Disk";
    }
    readonly property var chain: {
        if (page || trash) return [at];
        const all = [];
        for (let p = at; ; p = p.split("/").slice(0, -1).join("/") || "/") {
            all.unshift(p);
            if (afar(p) === p) { all.unshift("network:"); break; }
            if (p === home || Computer.disks.some(d => d.away && d.path === p)) break;
            if (p === "/" || Computer.disks.some(d => d.letter && d.path === p)) { all.unshift("computer:"); break; }
        }
        return all;
    }

    // ---- What is picked
    readonly property var sel: chosen.length === 1 ? folder.about(chosen[0]) : chosen.length ? { many: chosen.length } : null
    function day(time: real): string {
        const days = Math.round((new Date().setHours(0, 0, 0, 0) - new Date(time).setHours(0, 0, 0, 0)) / 86400000);
        return days === 0 ? "today" : days === 1 ? "yesterday" : "on " + Qt.formatDate(new Date(time), new Date(time).getFullYear() === new Date().getFullYear() ? "d MMMM" : "d MMMM yyyy");
    }
    readonly property string words: {
        if (!sel) return "";
        if (sel.many) { const all = chosen.map(p => folder.about(p)), sum = all.reduce((n, a) => n + (a.bytes ?? 0), 0); return sum ? folder.sizeWord(sum) + " in files" : "Folders"; }
        return sel.kind + ", " + (sel.folder ? sel.size.toLowerCase() : sel.size) + (low ? "" : ", changed " + day(sel.time));
    }

    // ---- Doing things
    property string naming: ""
    property string note: ""
    function packed(path: string): bool { return /\.(zip|7z|rar|tar|t?gz|xz|zst|bz2)$/i.test(path) }
    property bool unpacking: false
    function unpack(path: string, names: var): void { unpacking = true; Mover.unpack(path, names); }
    function open(path: string): void {
        if (trash) { ask.show("Put it back first", "Things in the trash cannot be opened.", [{ name: "Leave it" }, { name: "Put back", blue: true, go: () => Mover.putBack([path]) }]); return; }
        if (folder.isFolder(path)) { go(path); return; }
        if (picking) { settle(); return; }
        if (packed(path)) { inside.show(path); return; }
        if (Computer.open(path)) return;
        const get = [[/\.(docx?|dotx?|odt|rtf|xlsx?|ods|csv|pptx?|ppsx?|odp|pages|numbers|wps)$/i, "LibreOffice", "org.libreoffice.LibreOffice"], [/\.(epub|mobi|azw3?|fb2)$/i, "calibre", "com.calibre_ebook.calibre"], [/\.(psd|xcf)$/i, "GIMP", "org.gimp.GIMP"], [/\.kra$/i, "Krita", "org.kde.krita"], [/\.blend$/i, "Blender", "org.blender.Blender"], [/\.torrent$/i, "qBittorrent", "org.qbittorrent.qBittorrent"]].find(g => g[0].test(path));
        if (get) ask.show("Get " + get[1] + "?", "It opens this kind of file, and it is free. You hear when it is ready.", [{ name: "Cancel" }, { name: "Get it", blue: true, go: () => Computer.start(["/usr/lib/glos/glos-get", "get", get[2]]) }]);
        else if (!look.show(path)) say("No app here can open this kind of file.");
    }
    function openPicked(): void { if (picking && !picksFolder) settle(); else if (chosen.length === 1) open(chosen[0]); else for (const p of chosen.slice(0, 10)) if (!folder.isFolder(p)) open(p); }
    function throwAway(paths: var): void {
        if (!paths.length || picking) return;
        if (trash) { const n = paths.length === 1 ? "\u201c" + paths[0].split("/").pop() + "\u201d" : paths.length + " things"; ask.show("Delete " + n + " for good?", "This cannot be undone.", [{ name: "Delete", go: () => Mover.eraseForGood(paths) }, { name: "Keep", blue: true }]); }
        else Mover.trash(paths);
    }
    function empty(): void { ask.show("Empty the trash?", "Everything in it is deleted for good. This cannot be undone.", [{ name: "Empty the trash", go: () => { Mover.emptyTrash(); win.sound("trash"); } }, { name: "Keep", blue: true }]) }
    function bring(paths: var, to: string, copy: bool, after: var): void {
        if (!paths.length || !folder.isFolder(to) || ["computer:", "network:"].includes(to)) return;
        if (to === "trash:") { Mover.trash(paths); return; }
        const work = answer => { copy ? Mover.copy(paths, to, answer) : Mover.move(paths, to, answer); after?.(); };
        const taken = Mover.clashes(paths, to);
        if (!taken.length) { work("both"); return; }
        const one = taken.length === 1;
        ask.show(one ? "\u201c" + taken[0] + "\u201d is there already" : taken.length + " of these names are there already", "Replace puts the old " + (one ? "one" : "ones") + " in the trash.",
            [{ name: "Cancel" }, ...(paths.length > taken.length ? [{ name: "Skip", go: () => work("skip") }] : []), { name: "Replace", go: () => work("replace") }, { name: "Keep both", blue: true, go: () => work("both") }]);
    }
    readonly property bool writable: !trash && !page && folder.problem === ""
    function paste(): void { const h = Mover.held(); if (writable && h.paths?.length) bring(h.paths, at, !h.cut, () => { if (h.cut) { Mover.letGo(); cut = []; } }) }
    property var cut: []
    function hold(isCut: bool): void { if (!chosen.length || trash || picking) return; Mover.hold(chosen, isCut); cut = isCut ? chosen : [] }
    property var fresh: [] // a new folder asks for its name at once
    function makeFolder(): void { if (!writable) return; folder.find = ""; search.text = ""; fresh = [1]; Mover.makeFolder(at) }
    function sound(name: string): void { Computer.start(["/usr/lib/glos/glos-sound", name]) }
    function say(text: string): void { note = text; hush.restart() }
    Timer { id: hush; interval: 7000; onTriggered: win.note = "" }
    Connections {
        target: Mover
        function onFinished(made, problem) {
            if (made.length) folder.show(made.filter(p => p.split("/").slice(0, -1).join("/") === folder.path));
            if (win.fresh.length && made.length === 1 && !problem) win.naming = made[0];
            win.fresh = [];
            if (win.unpacking && made.length && !problem) win.say("Unpacked. " + (made.length === 1 ? "It is \u201c" + made[0].split("/").pop() + "\u201d, next to the packed file." : "The " + made.length + " things are next to the packed file."));
            win.unpacking = false;
            if (problem && problem !== "Stopped.") win.say(problem);
        }
    }
    Connections { target: Computer; function onSaid(problem) { if (problem) win.say(problem) } function onConnected(path) { if (unlock.open) unlock.close(); if (path) win.go(path) } function onLocked(device, wrong) { if (wrong) win.sound("no"); unlock.ask(device, Computer.disks.find(d => d.device === device)?.name ?? "This drive", wrong) } }
    Timer { interval: 4000; repeat: true; running: win.active; triggeredOnStart: true; onTriggered: { Computer.look(); if (win.computer) Computer.measure(); } }
    onComputerChanged: if (computer) Computer.measure()

    // ---- Volumes: what the disk of GlOS is divided into
    readonly property var pieces: picking ? [] : Computer.layout.pieces ?? []
    readonly property var volumeC: titled("C")
    readonly property bool roomy: volumeC !== null && volumeC.most - volumeC.least >= 5e9 && !pieces.some(p => p.kind === "free" && p.size >= 5e9) // for one more, out of C
    function titled(letter: string): var {
        const v = pieces.find(p => p.letter === letter);
        return v?.path ? Object.assign({}, v, { name: (v.name || "Volume") + " (" + letter + ":)" }) : null;
    }
    function before(room: var): var { const v = pieces[pieces.findIndex(p => p.kind === "free" && p.from === room.from) - 1]; return v?.letter ? titled(v.letter) : null } // only the one right before it can take it
    function volumeActs(letter: string): var {
        const v = titled(letter);
        if (!v || Computer.changing) return [];
        const other = letter !== "C";
        return [{ name: "Open", go: () => go(v.path) }, { name: "Open in a new tab", go: () => newTab(v.path) },
            { name: "Change size", line: true, off: v.most - v.least < 1e9, go: () => volume.change(v) }, { name: "Rename", off: !other, go: () => { called.old = pieces.find(p => p.letter === letter).name; called.letter = letter; } },
            { name: "Choose where apps go", go: () => Computer.start(["glos-settings", "Apps"]) },
            { name: "Remove", line: true, off: !other, go: () => Computer.layout.apps === letter ? ask.show("Your store apps are kept on " + v.name, "Move them somewhere else first.", [{ name: "Cancel" }, { name: "Open Settings", blue: true, go: () => Computer.start(["glos-settings", "Apps"]) }]) : ask.show("Remove " + v.name + "?", "Everything on it is erased. This cannot be undone.", [{ name: "Remove", go: () => Computer.change(["remove", Computer.layout.mark, letter]) }, { name: "Keep", blue: true }]) }];
    }
    QtObject { id: called; property string letter; property string old } // the one that gets a new name
    Connections { target: Computer; function onChanged(letter, problem) { if (problem && !volume.open && !unlock.open) win.say(problem) } }

    Folder { id: folder; path: win.home; hidden: Settings.all.fileHidden ?? false; order: Settings.all.fileOrder ?? "name"; only: win.looks; backwards: Settings.all.fileBack ?? false; onShown: row => view.positionViewAtIndex(row, GridView.Contain) }
    Component.onCompleted: {
        if (picking) {
            const at = [wanted.folder, Settings.all.pickAt, folderOf(saving ? StandardPaths.DownloadLocation : StandardPaths.HomeLocation)].find(p => p && folder.isFolder(p));
            tabs = [{ at: at ?? home, past: [], next: [] }];
            if (saving) { nameField.text = wanted.name ?? ""; nameField.input.forceActiveFocus(); nameField.input.select(0, nameField.text.replace(/(\.tar)?\.\w+$/, "").length); }
            else desk.forceActiveFocus();
            return;
        }
        const said = Qt.application.arguments.slice(1), show = said[0] === "--show";
        if (said[0] === "--stick" && said[1]) { Computer.connectDisk(said[1]); desk.forceActiveFocus(); return; }
        if (said[0] === "--empty") { change({ at: "trash:" }); empty(); return; }
        const path = folder.whole(said[show ? 1 : 0] ?? "");
        if (show && path) { change({ at: path.split("/").slice(0, -1).join("/") || "/" }); folder.show([path]); }
        else if (path && (["computer:", "network:"].includes(path) || folder.isFolder(path))) change({ at: path });
        else if (path) { change({ at: path.split("/").slice(0, -1).join("/") || "/" }); folder.show([path]); if (packed(path)) { inside.show(path); return; } } // a packed file, opened from elsewhere
        desk.forceActiveFocus();
    }

    function acts(on: bool): var { // the menu for what is picked, or for the folder
        const many = chosen.length > 1, one = chosen.length === 1 ? chosen[0] : "", dir = one !== "" && sel?.folder;
        const orders = [["name", "Sort by name"], ["time", "Newest first"], ["size", "Largest first"], ["kind", "Sort by kind"]].map(([id, name], n) => ({ name: name, line: n === 0, tick: folder.order === id, go: () => Settings.set("fileOrder", id) }));
        if (picking) return on ? [{ name: "Open", off: !dir, go: () => go(one) }, { name: "Quick Look", key: "Space", off: many || dir, go: () => look.show(one) }, { name: "Rename", key: "F2", off: many, go: () => naming = one }] : [{ name: "New folder", key: "Ctrl+Shift+N", off: !writable, go: () => makeFolder() }, ...orders];
        if (trash) return on ? [{ name: "Put back", go: () => Mover.putBack(chosen) }, { name: "Delete for good", go: () => throwAway(chosen) }] : [{ name: "Empty the trash", off: !folder.count, go: () => empty() }, ...orders];
        if (!on) return [{ name: "New folder", key: "Ctrl+Shift+N", off: !writable, go: () => makeFolder() }, { name: "Paste", key: "Ctrl+V", off: !writable || !Mover.held().paths?.length, go: () => paste() },
            { name: "Undo " + Mover.undoName, key: "Ctrl+Z", off: !Mover.undoName, go: () => Mover.undo() }, ...orders, { name: "Open Terminal here", line: true, go: () => Computer.start(["glos-terminal", win.at]) }];
        const apps = one && !dir ? Computer.appsFor(one).filter(a => !a.usual).slice(0, 3) : [];
        return [{ name: "Open", go: () => openPicked() }, { name: "Open in a new tab", off: !dir, go: () => newTab(one) }, ...apps.map(a => ({ name: "Open with " + a.name, go: () => Computer.openWith(one, a.id, false) })), { name: "Quick Look", key: "Space", off: many || dir, go: () => look.show(one) }, { name: "Check for viruses", go: () => Computer.start(["/usr/lib/glos/glos-virus", "show", ...chosen]) }, { name: "Add to desktop", off: at === home + "/Desktop", go: () => Computer.start(["/usr/lib/glos/glos-shortcut", ...chosen]) },
            { name: "Cut", key: "Ctrl+X", line: true, go: () => hold(true) }, { name: "Copy", key: "Ctrl+C", go: () => hold(false) }, { name: "Paste into it", off: !dir || !Mover.held().paths?.length, go: () => { const h = Mover.held(); bring(h.paths, one, !h.cut, () => { if (h.cut) Mover.letGo(); }); } },
            ...phonesNear.map(p => ({ name: "Send to " + p.name, off: chosen.some(f => folder.isFolder(f)), go: () => { Computer.start(["/usr/lib/glos/glos-phone", "send", p.id, ...chosen]); win.say("On its way to " + p.name + "."); } })), ...(one && backs && one.startsWith(home + "/") ? [{ name: "Earlier versions", go: () => earlier(one) }] : []),
            { name: "Rename", key: "F2", line: true, off: many, go: () => naming = one }, ...(one && packed(one) ? [{ name: "Unpack here", go: () => unpack(one, []) }] : []), { name: "Pack into one file", go: () => Mover.pack(chosen) }, { name: "Print", key: "Ctrl+P", off: !printable, go: () => Computer.start(["glos-print", ...chosen]) }, { name: "Use as wallpaper", off: !sel?.photo, go: () => Settings.set("wallpaper", one) },
            { name: "Move to trash", key: "Delete", line: true, go: () => throwAway(chosen) }];
    }

    Shortcut { sequences: ["Ctrl+N"]; enabled: !win.picking; onActivated: Computer.start(["glos-files", win.at]) }
    Shortcut { sequences: ["Ctrl+T"]; enabled: !win.picking; onActivated: win.newTab(win.home) }
    Shortcut { sequences: ["Ctrl+W"]; onActivated: win.shutTab(win.tab) }
    Shortcut { sequences: ["Ctrl+Tab"]; onActivated: win.tab = (win.tab + 1) % win.tabs.length }
    Shortcut { sequences: ["Ctrl+Shift+N"]; onActivated: win.makeFolder() }
    Shortcut { sequences: ["Ctrl+F"]; onActivated: { win.finding = true; search.input.forceActiveFocus() } }
    Shortcut { sequences: ["Ctrl+L"]; onActivated: way.typing = true }
    readonly property bool printable: !picking && !trash && chosen.length > 0 && chosen.length <= 200 && chosen.every(p => /\.(pdf|jpe?g|png|webp|gif|bmp|tiff?|heic|avif|svg|txt|md|log|csv)$/i.test(p))
    Shortcut { sequences: ["Ctrl+P"]; enabled: win.printable; onActivated: Computer.start(["glos-print", ...win.chosen]) }
    Shortcut { sequences: ["Ctrl+H"]; onActivated: Settings.set("fileHidden", !folder.hidden) }
    Shortcut { sequences: ["Ctrl+Z"]; onActivated: Mover.undo() }
    Shortcut { sequences: ["Alt+Left", "Back"]; onActivated: win.back() }
    Shortcut { sequences: ["Alt+Right", "Forward"]; onActivated: win.ahead() }
    Shortcut { sequences: ["Alt+Up"]; onActivated: win.up() }
    Shortcut { sequences: ["F5"]; onActivated: folder.again() }

    property bool backs: false // a backup is kept
    onActiveChanged: if (active) backs = folder.peek(home + "/.config/glos/backup").includes("drive=")
    // ---- Phones that are linked and near, and what the backup kept of a file
    property var phonesNear: []
    Asker { id: phoner; onSaid: what => win.phonesNear = what.all ?? [] }
    Timer { interval: 6000; repeat: true; triggeredOnStart: true; running: win.active && !win.picking && (Settings.all.phone ?? false); onTriggered: phoner.ask(["/usr/lib/glos/glos-phone", "near"]) }
    function earlier(path: string): void {
        const got = Computer.run(["/usr/lib/glos/glos-backup", "earlier", path]), name = path.split("/").pop();
        const all = got.ok ? got.out.split("\n").filter(l => l).map(l => l.split("\t")).slice(0, 10) : [];
        if (!all.length) { ask.show(got.ok ? "No earlier versions" : "The backup drive is not here", got.ok ? "The backup has kept nothing else of \u201c" + name + "\u201d." : "Plug it in to see what it kept of \u201c" + name + "\u201d.", [{ name: "OK", blue: true }]); return; }
        const when = d => d === "last" ? "As in the last backup" : (t => Qt.formatDate(t, "d MMMM yyyy") + ", " + When.time(t))(new Date(d.replace(/\./, ":").replace(" ", "T")));
        const p = desk.mapToItem(menu, desk.width / 2 - 110, 60);
        menu.show(all.map(([day, file]) => ({ name: when(day), go: () => ask.show("\u201c" + name + "\u201d, " + when(day).replace(/^As/, "as"), "Put back gives you a copy next to the one of now.", [{ name: "Cancel" }, ...(folder.isFolder(file) ? [] : [{ name: "Look at it", go: () => win.open(file) }]), { name: "Put back", blue: true, go: () => Mover.copy([file], path.split("/").slice(0, -1).join("/"), "both") }]) })), p.x, p.y);
    }

    property bool finding: false // in a narrow window the search takes the place of the path
    readonly property bool list: Settings.all.fileList ?? false

    frame: [
        BackButton { x: 12; y: 9; opacity: win.tabs[win.tab].past.length ? 1 : 0.72; onUsed: win.back() },
        GlassKey { x: 50; y: 11; visible: !win.slim; name: "Forward"; enabled: win.tabs[win.tab].next.length > 0; path: Icons.ahead; onUsed: win.ahead() },
        // ---- The path. Press a part to go there, or beside it to type one.
        Item {
            id: way
            property bool typing: false
            visible: !win.slim || !win.finding
            x: win.paneLeft; y: 11
            width: win.width - x - (win.slim ? 186 : 330) - (clear.visible ? clear.width + 8 : 0); height: 30
            Slab { anchors.fill: parent; radius: 15; high: Tone.field; dent: Qt.vector3d(1, 3, 0.22) }
            MouseArea { anchors.fill: parent; onClicked: way.typing = true }
            Image { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 21; height: 21; sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectFit; source: "file:///usr/share/glos/shell/icons/pic-" + (folder.about(win.at).picture || "folder-blue") + ".png" }
            Row {
                x: 34; visible: !way.typing
                height: 30
                Repeater {
                    model: win.chain.slice(win.width < 860 ? -2 : -5)
                    Row {
                        id: crumb
                        required property var modelData
                        required property int index
                        readonly property bool last: modelData === win.at
                        height: 30
                        Glyph { visible: crumb.index > 0; anchors.verticalCenter: parent.verticalCenter; size: 11; thick: 3.4; color: Tone.glassInk; path: Icons.next }
                        Press {
                            name: win.place(crumb.modelData)
                            width: Math.min(word.implicitWidth, Math.max((way.width - 60) / 2, way.width - 74 - win.chain.slice(win.width < 860 ? -2 : -5).reduce((n, c) => n + (win.place(c) === name ? 0 : win.place(c).length * 8 + 34), 0))) + 14; height: 24
                            anchors.verticalCenter: parent.verticalCenter
                            onUsed: win.go(crumb.modelData)
                            Rectangle { anchors.fill: parent; radius: 12; color: Qt.rgba(1, 1, 1, Look.dim ? 0.18 : 0.5); visible: parent.lit && !crumb.last }
                            GlassText { id: word; x: 7; width: parent.width - 14; height: parent.height; weight: crumb.last ? Font.DemiBold : Font.Medium; text: parent.name; elide: Text.ElideMiddle }
                            DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onDropped: drop => win.dropped(drop, crumb.modelData) }
                        }
                    }
                }
            }
            TextInput {
                visible: way.typing
                anchors { fill: parent; leftMargin: 38; rightMargin: 12 }
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                color: Tone.glassInk
                selectionColor: "#2f97e4"; selectedTextColor: "white"
                font { family: "Inter Variable"; pointSize: 9.75 }
                onVisibleChanged: if (visible) { text = win.page || win.trash ? "" : win.at.replace(win.home, "~"); forceActiveFocus(); selectAll(); }
                onActiveFocusChanged: if (!activeFocus) way.typing = false
                Keys.onEscapePressed: desk.forceActiveFocus()
                onAccepted: { const p = text.trim().replace(/^~/, win.home).replace(/(.)\/+$/, "$1"); desk.forceActiveFocus(); folder.isFolder(p) ? win.go(p) : win.say("There is no folder at \u201c" + text.trim() + "\u201d."); }
            }
        },
        GlassButton { id: clear; visible: win.trash && folder.count > 0 && !win.picking && way.visible; x: way.x + way.width + 8; y: 11; name: "Empty trash"; onUsed: win.empty() },
        Field {
            id: search
            visible: !win.slim || win.finding
            x: win.slim ? win.paneLeft : win.width - 322; y: 11
            width: win.slim ? win.width - x - 186 : 136
            hint: "Search"
            enabled: !win.page
            onTyped: pause.restart()
            onAccepted: { folder.find = text; desk.forceActiveFocus(); folder.pick(0) }
            onEscaped: { text = ""; folder.find = ""; win.finding = false; desk.forceActiveFocus() }
            Timer { id: pause; interval: 180; onTriggered: folder.find = search.text }
        },
        GlassKey { x: win.width - 180; y: 11; enabled: !win.page; name: win.list ? "Show as icons" : "Show as a list"; thick: 2; path: win.list ? Icons.grid : Icons.list; onUsed: Settings.set("fileList", !win.list) },
        GlassKey { id: more; x: win.width - 150; y: 11; name: "More"; size: 18; thick: 3.4; path: Icons.more; onUsed: menu.show([{ name: "New folder", key: "Ctrl+Shift+N", off: !win.writable, go: () => win.makeFolder() }, { name: "Empty the trash", off: !win.trash || !folder.count, go: () => win.empty() }, { name: "New tab", key: "Ctrl+T", off: win.picking, go: () => win.newTab(win.home) }, { name: "Find in this folder", key: "Ctrl+F", off: !win.slim, go: () => { win.finding = true; search.input.forceActiveFocus() } }, { name: "Undo " + Mover.undoName, key: "Ctrl+Z", off: !Mover.undoName, go: () => Mover.undo() }, { name: "Hidden files", tick: folder.hidden, line: true, go: () => Settings.set("fileHidden", !folder.hidden) }, { name: "Details bar", off: win.picking, tick: Settings.all.fileBar ?? true, go: () => Settings.set("fileBar", !(Settings.all.fileBar ?? true)) }], win.width - 266, 47) },
        // ---- Tabs
        Row {
            visible: win.tabs.length > 1
            x: win.paneLeft; y: 51
            spacing: 4
            Repeater {
                model: win.tabs.length > 1 ? win.tabs.length : 0
                Item {
                    id: leaf
                    required property int index
                    readonly property string path: win.tabs[index]?.at ?? ""
                    width: Math.min(160, (win.width - win.paneLeft - 10) / win.tabs.length - 4); height: 28
                    Slab { anchors.fill: parent; radius: 14; visible: leaf.index === win.tab; high: Tone.plate; lit: Qt.vector3d(1, 0, 0.6) }
                    Press { anchors.fill: parent; name: win.place(leaf.path); onUsed: win.tab = leaf.index; GlassText { x: 13; width: parent.width - 40; height: parent.height; text: parent.name; elide: Text.ElideMiddle } }
                    GlassKey { x: parent.width - 25; y: 3; width: 22; height: 22; size: 10; thick: 2.6; name: "Close tab " + win.place(leaf.path); path: Icons.cross; onUsed: win.shutTab(leaf.index) }
                    DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onEntered: hover.restart(); onExited: hover.stop(); onDropped: drop => { hover.stop(); win.dropped(drop, leaf.path); } Timer { id: hover; interval: 700; onTriggered: win.tab = leaf.index } }
                }
            }
        },
        // ---- Places
        Column {
            id: places
            x: 10; y: 52
            width: win.slim ? 38 : 155
            spacing: 2
            Repeater {
                model: [[win.home, "Home", Icons.home], [win.folderOf(StandardPaths.DocumentsLocation), "Documents", Icons.doc], [win.folderOf(StandardPaths.PicturesLocation), "Pictures", Icons.pic], [win.folderOf(StandardPaths.MusicLocation), "Music", Icons.music], [win.folderOf(StandardPaths.DownloadLocation), "Downloads", Icons.fetch]]
                Place { required property var modelData; to: modelData[0]; name: modelData[1]; path: modelData[2] }
            }
        },
        // From the middle down: the trash, and this computer with its volumes. Each new one makes the list longer.
        Flickable {
            id: lower
            x: 10; y: Math.max(places.y + places.height + 10, Math.round(win.height / 2))
            width: places.width; height: Math.min(contentHeight, win.height - y - 10)
            contentHeight: volumes.height
            interactive: contentHeight > height
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: volumes
                readonly property bool open: Settings.all.fileVolumes ?? true
                width: parent.width
                spacing: 2
                Place { visible: !win.picking; to: "trash:"; name: "Trash"; path: Icons.bin }
                Place {
                    to: "computer:"; name: "This computer"; path: Icons.drive
                    GlassKey { visible: !win.slim; anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter } width: 22; height: 24; size: 11; thick: 3; name: volumes.open ? "Hide volumes" : "Show volumes"; path: volumes.open ? Icons.down : Icons.next; onUsed: Settings.set("fileVolumes", !volumes.open) }
                }
                Repeater {
                    model: volumes.open ? Computer.disks : []
                    Place {
                        required property var modelData
                        x: win.slim ? 0 : 12; width: volumes.width - x
                        to: modelData.path; name: modelData.name; path: modelData.away ? Icons.stick : Icons.drive
                        onUsed: if (!to) Computer.connectDisk(modelData.device)
                        spare: out.visible ? 22 : 0
                        GlassKey { id: out; visible: parent.modelData.away && parent.modelData.path !== "" && !win.slim; anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter } width: 24; height: 24; size: 13; name: "Take out " + parent.name; path: Icons.eject; onUsed: { if (win.at.startsWith(parent.to)) win.go(win.home); Computer.eject(parent.modelData.device) } }
                    }
                }
                Place { to: "network:"; name: "Network"; path: Icons.net }
            }
        },
        // ---- The answer for another app
        Item {
            visible: win.picking
            x: win.paneLeft; y: win.height - win.paneBottom
            width: win.width - x - 10; height: win.paneBottom
            FileArt { id: pic; visible: !win.saving && win.sel !== null; anchors.verticalCenter: parent.verticalCenter; width: win.low ? 32 : 45; height: win.low ? 30 : 42; picture: win.sel?.picture ?? "file-other"; path: win.sel?.path ?? ""; photo: win.sel?.photo ?? false }
            Column {
                visible: !win.saving
                anchors.verticalCenter: parent.verticalCenter
                x: pic.visible ? pic.width + 10 : 6; width: answers.x - x - 10
                GlassText { width: parent.width; height: 18; size: win.low ? 13 : 14; weight: Font.DemiBold; elide: Text.ElideMiddle; text: win.sel?.many ? win.sel.many + " picked" : win.sel?.name ?? (win.picksFolder ? win.place(win.at) : win.wanted?.title.split(/ [-\u2013\u2014] /)[0] || "Choose a file") }
                GlassText { width: parent.width; height: 17; elide: Text.ElideRight; text: win.sel ? win.words : win.picksFolder ? "Pick a folder, or choose this one" : win.wanted?.many ? "Pick one file or more" : "Pick a file" }
            }
            Field { id: nameField; visible: win.saving; anchors.verticalCenter: parent.verticalCenter; width: answers.x - 10; path: Icons.pen; hint: "Name"; onAccepted: win.settle(); onEscaped: win.answer([]) }
            Row {
                id: answers
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8
                GlassButton {
                    id: kinds
                    readonly property var all: win.wanted?.filters ?? []
                    visible: all.length > 1 && !win.slim && !win.picksFolder
                    width: Math.min(170, 44 + letters.advanceWidth)
                    name: ""
                    Accessible.name: "Kinds of files"
                    TextMetrics { id: letters; text: kinds.all[win.sieve]?.name ?? ""; font { family: "Inter Variable"; pointSize: 9.75; weight: Font.DemiBold } }
                    GlassText { x: 14; width: parent.width - 40; height: parent.height; weight: Font.DemiBold; elide: Text.ElideRight; text: letters.text }
                    Glyph { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } size: 11; thick: 3; color: Tone.glassInk; path: Icons.down }
                    onUsed: { const p = mapToItem(menu, 0, 0); menu.show(all.map((f, n) => ({ name: f.name, tick: n === win.sieve, go: () => win.sieve = n })), p.x, p.y - 20 - all.length * 30) }
                }
                GlassButton { name: "Cancel"; onUsed: win.answer([]) }
                GlassButton { blue: true; width: Math.max(78, name.length * 8 + 28); enabled: win.ready; name: win.wanted?.button ?? ""; onUsed: win.settle() }
            }
        },
        // ---- What is picked, or what is happening
        Item {
            visible: win.told && !win.picking
            x: win.paneLeft; y: win.height - win.paneBottom
            width: win.width - x - 10; height: win.paneBottom
            FileArt { id: big; visible: !Mover.busy; anchors.verticalCenter: parent.verticalCenter; width: win.low ? 32 : 45; height: win.low ? 30 : 42; picture: win.sel?.picture ?? "file-other"; path: win.sel?.path ?? ""; photo: win.sel?.photo ?? false }
            Column {
                visible: !Mover.busy
                anchors.verticalCenter: parent.verticalCenter
                x: big.width + 10; width: buttons.x - x - 10
                GlassText { width: parent.width; height: 18; size: win.low ? 13 : 14; weight: Font.DemiBold; elide: Text.ElideMiddle; text: win.sel?.many ? win.sel.many + " picked" : win.sel?.name ?? "" }
                GlassText { width: parent.width; height: 17; text: win.words }
            }
            Row {
                id: buttons
                visible: !Mover.busy
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8
                GlassButton { visible: win.trash; name: "Delete"; onUsed: win.throwAway(win.chosen) }
                GlassButton { visible: win.trash; blue: true; width: 88; name: "Put back"; onUsed: Mover.putBack(win.chosen) }
                GlassButton { visible: !win.trash && !win.slim && !win.sel?.many && !win.sel?.folder; width: 96; name: look.visible ? "Close" : "Quick Look"; onUsed: look.visible ? look.shut() : look.show(win.chosen[0]) }
                GlassButton { visible: !win.trash && !win.sel?.many; blue: true; width: 78; name: "Open"; onUsed: win.openPicked() }
            }
            Column {
                visible: Mover.busy
                anchors.verticalCenter: parent.verticalCenter
                x: 6; width: parent.width - 100
                spacing: 6
                GlassText { width: parent.width; height: 17; weight: Font.DemiBold; elide: Text.ElideMiddle; text: Mover.doing }
                Slab {
                    width: parent.width; height: 9; radius: 4.5; high: Tone.well; dent: Qt.vector3d(1, 2, 0.3)
                    Slab { width: Math.max(9, parent.width * Mover.share); height: 9; radius: 4.5; high: "#9be8ff"; base: "#2f97e4"; upper: high; lower: base; Behavior on width { NumberAnimation { duration: 120 } } }
                }
            }
            GlassButton { visible: Mover.busy; anchors { right: parent.right; verticalCenter: parent.verticalCenter } name: "Stop"; onUsed: Mover.cancel() }
        }
    ]
    component Place: RailRow {
        id: spot
        property string to
        small: win.slim
        height: win.low ? 28 : 31
        chosen: to !== "" && (win.at === to || (to !== "/" && to !== win.home && win.at.startsWith(to + "/")))
        onUsed: if (to) win.go(to)
        Rectangle { anchors.fill: parent; radius: 10; color: "transparent"; border { width: 2; color: "#2f9fe8" } visible: drop.containsDrag }
        DropArea { id: drop; anchors.fill: parent; keys: ["text/uri-list"]; enabled: parent.to !== "" && !["computer:", "network:"].includes(parent.to); onDropped: d => win.dropped(d, spot.to) }
    }
    function dropped(drop: var, to: string): void {
        const paths = Mover.paths(drop.urls, drop.getDataAsString("application/x-glos-files")).filter(p => p !== to && p.split("/").slice(0, -1).join("/") !== to);
        if (!paths.length || !to) return;
        if (picking) { drop.accept(Qt.CopyAction); go(paths[0].split("/").slice(0, -1).join("/") || "/"); folder.show(paths); return; } // here a drop points at a file
        // Like everywhere: on the same disk it moves, to another one it copies, and Ctrl always copies.
        const copy = to !== "trash:" && (keys.ctrl || !Mover.sameDisk(paths[0], to));
        drop.accept(copy ? Qt.CopyAction : Qt.MoveAction);
        bring(paths, to, copy, null);
    }
    QtObject { id: keys; property bool ctrl: false }

    // ---- The page
    Item {
        id: desk
        anchors.fill: parent
        visible: !win.page
        focus: true
        Keys.enabled: !win.page // the folder behind that page is not seen, so no key may reach it
        property string typed: ""
        Timer { id: forget; interval: 900; onTriggered: desk.typed = "" }
        Keys.onReleased: event => { if (event.key === Qt.Key_Control) keys.ctrl = false }
        Keys.onPressed: event => {
            const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier;
            const step = (n) => { const to = Math.max(0, Math.min(folder.count - 1, folder.at < 0 ? (n === 1e6 ? n : 0) : folder.at + n)); folder.pick(to, false, shift); view.positionViewAtIndex(to, GridView.Contain); };
            const wide = win.list ? 1 : view.columns, tall = wide * Math.max(1, Math.floor(view.height / view.cellHeight) - 1);
            event.accepted = true;
            switch (event.key) {
            case Qt.Key_Control: keys.ctrl = true; event.accepted = false; break;
            case Qt.Key_Left: win.list ? win.back() : step(-1); break;
            case Qt.Key_Right: step(1); break;
            case Qt.Key_Up: step(-wide); break;
            case Qt.Key_Down: step(wide); break;
            case Qt.Key_PageUp: step(-tall); break;
            case Qt.Key_PageDown: step(tall); break;
            case Qt.Key_Home: step(-1e6); break;
            case Qt.Key_End: step(1e6); break;
            case Qt.Key_Return: case Qt.Key_Enter: win.openPicked(); break;
            case Qt.Key_Backspace: win.up(); break;
            case Qt.Key_Delete: win.throwAway(win.chosen); break;
            case Qt.Key_F2: if (win.chosen.length === 1 && !win.trash) win.naming = win.chosen[0]; break;
            case Qt.Key_Escape: win.cut.length ? win.cut = [] : search.text ? search.escaped() : win.picking ? win.answer([]) : folder.pickNone(); break;
            case Qt.Key_Menu: if (folder.at >= 0) win.askMenu(folder.at); break;
            case Qt.Key_Space: if (!desk.typed) { if (win.chosen.length === 1) look.show(win.chosen[0]); break; } // or part of a name
            default:
                if (ctrl && event.key === Qt.Key_A) folder.pickAll();
                else if (ctrl && event.key === Qt.Key_C) win.hold(false);
                else if (ctrl && event.key === Qt.Key_X) win.hold(true);
                else if (ctrl && event.key === Qt.Key_V) win.paste();
                else if (!ctrl && event.text.trim() + desk.typed && event.text >= " ") {
                    desk.typed += event.text; forget.restart();
                    const to = folder.startingWith(desk.typed, Math.max(0, folder.at + (desk.typed.length === 1 ? 1 : 0)));
                    if (to >= 0) { folder.pick(to); view.positionViewAtIndex(to, GridView.Contain); }
                } else event.accepted = false;
            }
        }

        Row {
            id: heads
            visible: win.list && folder.count > 0
            x: 12; y: 6; z: 1
            height: 28; width: parent.width - 24
            component Head: Press {
                property string by
                height: 28
                onUsed: { if (folder.order === by) Settings.set("fileBack", !folder.backwards); else { Settings.set("fileBack", false); Settings.set("fileOrder", by); } }
                PageText { id: said; anchors.verticalCenter: parent.verticalCenter; faint: true; text: parent.name; wrapMode: Text.NoWrap; font.weight: parent.lit ? Font.DemiBold : Font.Normal }
                Glyph { visible: folder.order === parent.by; x: said.width + 5; anchors.verticalCenter: parent.verticalCenter; size: 11; thick: 3; color: Tone.faint; path: Icons.down; rotation: folder.backwards ? 180 : 0 }
            }
            Item { width: 47; height: 1 }
            readonly property bool roomy: width >= 760
            Head { name: "Name"; by: "name"; width: heads.roomy ? heads.width * 0.46 - 47 : heads.width - 47 - (win.slim ? 96 : 226) }
            Head { name: "Changed"; by: "time"; width: heads.width * 0.22; visible: heads.roomy }
            Head { name: "Kind"; by: "kind"; width: heads.roomy ? heads.width * 0.20 : 130; visible: !win.slim }
            Head { name: "Size"; by: "size"; width: 84 }
        }
        GridView {
            id: view
            readonly property int columns: win.list ? 1 : Math.max(1, Math.floor((width + 4) / 104))
            anchors { fill: parent; leftMargin: 12; rightMargin: 12; topMargin: win.list ? 34 : 0; bottomMargin: 0 }
            topMargin: win.list ? 0 : 10; bottomMargin: 10
            cellWidth: Math.floor(width / columns); cellHeight: win.list ? 34 : 110 + (Tone.text - 1) * 40
            model: folder
            clip: true
            acceptedButtons: Qt.NoButton // dragging picks; the wheel and a finger scroll
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 400
            delegate: FileItem {
                width: GridView.view.cellWidth; height: GridView.view.cellHeight
                line: win.list; slim: win.slim; roomy: heads.roomy
                changed: { if (!line || !roomy) return ""; const d = win.day(time).replace(/^on /, ""); return d[0].toUpperCase() + d.slice(1) }
                here: desk.activeFocus && folder.at === index && !picked
                over: hand.over === index && !hand.pressed
                target: aim.into === index
                cut: win.cut.includes(path)
                naming: win.naming === path
                amount: line && folder ? view.model.amount(path) : ""
                onNamed: to => { win.naming = ""; Mover.rename(path, to); desk.forceActiveFocus() }
                onUnnamed: { win.naming = ""; desk.forceActiveFocus() }
            }
        }
        function rowAt(x: real, y: real): int { // the item itself, not the empty space round it
            const p = mapToItem(view.contentItem, x, y), n = view.indexAt(p.x, p.y);
            if (n < 0 || win.list) return n;
            const item = view.itemAtIndex(n), q = mapToItem(item, x, y);
            return q.x < 4 || q.x > item.width - 4 || q.y < 2 || q.y > item.height - 2 ? -1 : n;
        }
        MouseArea {
            id: hand
            property int over: -1
            property point from
            property point begin // in the list itself, so that scrolling does not lose it
            property int row: -1
            property bool boxed: false
            property var kept: []
            anchors { fill: parent; topMargin: win.list ? 34 : 0; rightMargin: 12 }
            hoverEnabled: true
            preventStealing: true // or the window itself would be dragged
            onPressedChanged: if (!pressed) boxed = false
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton
            enabled: win.naming === ""
            onExited: over = -1
            onPressed: mouse => {
                if (mouse.source === Qt.MouseEventSynthesizedByQt) { over = -1; mouse.accepted = false; return; } // a finger: the list scrolls, see below
                desk.forceActiveFocus();
                keys.ctrl = mouse.modifiers & Qt.ControlModifier;
                if (mouse.button === Qt.BackButton) { win.back(); return; }
                if (mouse.button === Qt.ForwardButton) { win.ahead(); return; }
                from = Qt.point(mouse.x, mouse.y);
                begin = mapToItem(view.contentItem, mouse.x, mouse.y);
                row = desk.rowAt(mouse.x + x, mouse.y + y);
                boxed = false;
                const shift = mouse.modifiers & Qt.ShiftModifier;
                if (mouse.button === Qt.RightButton) {
                    if (row >= 0 && !folder.get(row).path) return;
                    if (row < 0) folder.pickNone(); else if (!win.chosen.includes(folder.get(row).path)) folder.pick(row);
                    const p = mapToItem(menu, mouse.x, mouse.y);
                    menu.show(win.acts(row >= 0), p.x, p.y);
                } else if (mouse.button === Qt.MiddleButton) {
                    if (row >= 0 && folder.get(row).folder) win.newTab(folder.get(row).path);
                } else if (row < 0) { kept = keys.ctrl ? win.chosen : []; if (!keys.ctrl && !shift) folder.pickNone(); }
                else if (keys.ctrl || shift) folder.pick(row, keys.ctrl, shift);
                else if (!win.chosen.includes(folder.get(row).path)) folder.pick(row);
                if (mouse.button === Qt.LeftButton && row >= 0) load.prepare(row);
            }
            onPositionChanged: mouse => {
                if (!pressed) { over = desk.rowAt(mouse.x + x, mouse.y + y); return; }
                if (pressedButtons !== Qt.LeftButton || (!boxed && Math.hypot(mouse.x - from.x, mouse.y - from.y) < 7)) return;
                if (row >= 0) { if (win.chosen.length) load.carry(); return; }
                boxed = true;
                const p = mapToItem(view.contentItem, mouse.x, mouse.y);
                box.x = Math.min(p.x, begin.x); box.y = Math.min(p.y, begin.y); box.width = Math.abs(p.x - begin.x); box.height = Math.abs(p.y - begin.y);
                const c0 = Math.max(0, Math.floor((box.x + 6) / view.cellWidth)), c1 = Math.min(view.columns - 1, Math.floor((box.x + box.width - 6) / view.cellWidth));
                const r0 = Math.max(0, Math.floor((box.y + 6) / view.cellHeight)), r1 = Math.floor((box.y + box.height - 6) / view.cellHeight);
                const rows = [];
                for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) if (r * view.columns + c < folder.count) rows.push(r * view.columns + c);
                folder.pickRows(rows, false);
                if (kept.length) folder.pickRows([...Array(folder.count).keys()].filter(n => kept.includes(folder.get(n).path)), true);
            }
            onReleased: mouse => {
                // A plain press on one of many picks just that one, but only when it did not become a drag.
                if (mouse.button === Qt.LeftButton && row >= 0 && !boxed && !(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) && win.chosen.length > 1 && !load.moved) folder.pick(row);
                boxed = false; load.moved = false;
            }
            onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton && row >= 0 && !mouse.modifiers) win.open(folder.get(row).path) }
            // A finger: a tap picks, two open, holding it down asks what to do.
            TapHandler {
                acceptedDevices: PointerDevice.TouchScreen
                longPressThreshold: 0.5
                function pick(): int {
                    const n = desk.rowAt(point.pressPosition.x + hand.x, point.pressPosition.y + hand.y);
                    desk.forceActiveFocus();
                    if (n < 0) folder.pickNone(); else if (!win.chosen.includes(folder.get(n).path)) folder.pick(n);
                    return n;
                }
                onSingleTapped: { const n = pick(); if (n >= 0 && win.chosen.length > 1) folder.pick(n) }
                onDoubleTapped: { const n = pick(); if (n >= 0) win.open(folder.get(n).path) }
                onLongPressed: { const n = pick(); if (n >= 0 && !folder.get(n).path) return; const p = hand.mapToItem(menu, point.pressPosition.x, point.pressPosition.y); menu.show(win.acts(n >= 0), p.x, p.y) }
            }
        }
        Timer { // near the edge while dragging a box, the list moves along
            interval: 16; repeat: true
            running: hand.boxed && (hand.mouseY < 16 || hand.mouseY > hand.height - 16)
            onTriggered: view.contentY = Math.max(-view.topMargin, Math.min(Math.max(-view.topMargin, view.contentHeight - view.height + view.bottomMargin), view.contentY + (hand.mouseY < 16 ? -9 : 9)))
        }
        Rectangle { id: box; parent: view.contentItem; visible: hand.boxed; z: 3; radius: 4; color: Qt.rgba(47 / 255, 159 / 255, 232 / 255, 0.16); border { width: 1; color: Qt.rgba(47 / 255, 159 / 255, 232 / 255, 0.7) } }

        // What goes along with the pointer when files are dragged, here or to another app.
        Item {
            id: load
            property bool moved: false
            property bool begun: false
            property bool ready: false
            function prepare(row: int): void { // at the press, so that a quick drag does not have to wait for its picture
                begun = ready = false;
                const item = view.itemAtIndex(row);
                item?.grabToImage(shot => { Drag.imageSource = shot.url; ready = true; if (begun && hand.pressed) lift(); }, Qt.size(item.width, item.height));
            }
            function carry(): void { if (begun) return; begun = moved = true; if (ready) lift(); }
            function lift(): void { const all = Mover.uris(win.chosen); Drag.mimeData = { "text/uri-list": all, "application/x-glos-files": all }; Drag.active = true; }
            Drag.dragType: Drag.Automatic
            Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
            Drag.proposedAction: Qt.MoveAction
            Drag.hotSpot: Qt.point(40, 40)
            Drag.onDragFinished: { Drag.active = false; moved = begun = false; aim.into = -1 }
        }
        DropArea {
            id: aim
            property int into: -1
            anchors.fill: parent
            keys: ["text/uri-list"]
            onPositionChanged: drag => { const n = desk.rowAt(drag.x, drag.y), f = n >= 0 ? folder.get(n) : null; into = f?.folder && !win.chosen.includes(f.path) ? n : -1; }
            onExited: into = -1
            onDropped: drop => { const n = into; into = -1; win.dropped(drop, n >= 0 ? folder.get(n).path : win.at) }
            Rectangle { anchors { fill: parent; margins: 3 } radius: 11; visible: aim.containsDrag && aim.into < 0; color: "transparent"; border { width: 2; color: Qt.rgba(47 / 255, 159 / 255, 232 / 255, 0.6) } }
        }
        ScrollMark { view: view }

        Column {
            anchors.centerIn: parent
            width: parent.width - 60
            visible: folder.count === 0 && !folder.looking
            spacing: 4
            PageText { width: parent.width; horizontalAlignment: Text.AlignHCenter; strong: true; size: 15; text: folder.problem || (folder.find ? "Nothing here matches \u201c" + folder.find.trim() + "\u201d" : win.trash ? "The trash is empty" : win.picksFolder ? "No folders in here" : win.looks.length ? "No files of this kind here" : "This folder is empty") }
            PageText { width: parent.width; horizontalAlignment: Text.AlignHCenter; faint: true; text: folder.problem ? "" : folder.find ? "The folders inside were searched too." : win.trash ? "What you throw away waits here until you empty it." : win.picking ? "" : "Drag files here to add them." }
        }
    }
    function askMenu(row: int): void { const item = view.itemAtIndex(row); if (!item) return; const p = item.mapToItem(menu, item.width / 2, item.height / 2); menu.show(acts(true), p.x, p.y); }

    // ---- The network: folders of other computers, and phones
    NetPage {
        id: net
        anchors.fill: parent
        visible: win.network
        onOpened: path => win.go(path)
        onWants: (name, wrong) => who.ask(name, wrong)
        onDoubts: (name, text) => ask.show("Is this the computer you mean?", "You have not opened \u201c" + name + "\u201d before. Go on if you know it.", [{ name: "Cancel", go: () => net.doing = "" }, { name: "Go on", blue: true, go: () => net.open(net.doing, net.calling, { trust: true }) }])
    }

    // ---- This computer: the disks and how full they are
    Flickable {
        anchors.fill: parent
        visible: win.computer
        contentHeight: cards.height + 32
        clip: true
        Column {
            id: cards
            x: 20; y: 16
            width: parent.width - 40
            spacing: 12
            Item {
                width: parent.width; height: 28
                PageText { size: 20; strong: true; text: "This computer"; font.letterSpacing: -0.3 }
                PageButton { visible: win.roomy; enabled: Computer.changing === ""; anchors.right: parent.right; name: "New volume"; onUsed: volume.make(win.volumeC, 0) }
            }
            component DiskCard: Press {
                id: disk
                required property var modelData
                readonly property bool volumes: (modelData.letter ?? "") !== "" && win.titled(modelData.letter) !== null
                readonly property bool naming: volumes && called.letter === modelData.letter
                function menuAt(x: real, y: real): void { const p = mapToItem(menu, x, y), acts = win.volumeActs(modelData.letter); if (acts.length) menu.show(acts, p.x, p.y) }
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => { if (mouse.button === Qt.RightButton && volumes) menuAt(mouse.x, mouse.y) }
                readonly property real full: modelData.size ? 1 - modelData.free / modelData.size : 0
                name: modelData.name
                width: cards.width; height: modelData.size ? 74 : 60
                onClicked: mouse => { if (mouse.button === Qt.LeftButton) go() }
                Keys.onReturnPressed: go()
                Keys.onEnterPressed: go()
                Keys.onSpacePressed: go()
                function go(): void { modelData.path ? win.go(modelData.path) : Computer.connectDisk(modelData.device) }
                Rectangle { anchors.fill: parent; radius: 13; color: Tone.card }
                Rectangle { anchors.fill: parent; radius: 13; color: Tone.under; visible: disk.lit }
                Image { visible: !disk.modelData.size; x: 15; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; sourceSize: Qt.size(128, 128); source: "file:///usr/share/glos/shell/icons/pic-folder-blue.png" }
                Glyph { visible: !!disk.modelData.size; x: 21; anchors.verticalCenter: parent.verticalCenter; size: 28; thick: 1.6; color: Tone.ink; path: disk.modelData.away ? Icons.stick : Icons.drive }
                Column {
                    x: 72; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 90 - (disk.volumes ? 34 : 0)
                    spacing: 3
                    PageText { visible: !disk.naming; width: parent.width; strong: true; text: disk.modelData.name }
                    Field {
                        visible: disk.naming
                        width: Math.min(260, parent.width); height: 26
                        onPage: true; path: ""; hint: "Name"; input.maximumLength: 24
                        onVisibleChanged: if (visible) { text = called.old; input.forceActiveFocus(); input.selectAll(); }
                        onAccepted: { const to = text.trim(), letter = called.letter; called.letter = ""; if (to && to !== called.old) Computer.change(["name", Computer.layout.mark, letter, to]) }
                        onEscaped: called.letter = ""
                    }
                    Slab {
                        visible: !!disk.modelData.size && disk.modelData.path !== ""
                        width: parent.width; height: 9; radius: 4.5; high: Tone.well; dent: Qt.vector3d(1, 2, 0.3)
                        Slab { width: Math.max(9, parent.width * disk.full); height: 9; radius: 4.5; high: disk.full > 0.9 ? "#ffb59c" : "#9be8ff"; base: disk.full > 0.9 ? "#d9482a" : "#2f97e4"; upper: high; lower: base }
                    }
                    PageText { width: parent.width; faint: true; text: disk.modelData.note ?? (disk.modelData.path ? folder.sizeWord(disk.modelData.free) + " free of " + folder.sizeWord(disk.modelData.size) : folder.sizeWord(disk.modelData.size) + (disk.modelData.locked ? ", locked" : "")) }
                }
                Press {
                    visible: disk.volumes
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    width: 30; height: 30
                    name: "What to do with " + disk.modelData.name
                    onUsed: disk.menuAt(x + width - 196, y + height + 4)
                    Rectangle { anchors.fill: parent; radius: 15; color: Tone.under; visible: parent.lit }
                    Glyph { anchors.centerIn: parent; size: 16; thick: 3; color: Tone.ink; path: Icons.more }
                }
            }
            Repeater { model: [{ name: "Home", path: win.home, note: "Your own files" }, ...Computer.disks.filter(d => d.letter)]; DiskCard {} }
            Repeater { // a volume that was damaged, or half made when the power went
                model: win.pieces.filter(p => p.letter && !p.path)
                Item {
                    id: broken
                    required property var modelData
                    width: cards.width; height: 52
                    Rectangle { anchors.fill: parent; radius: 13; color: Tone.card }
                    Glyph { x: 21; anchors.verticalCenter: parent.verticalCenter; size: 28; thick: 1.6; color: Tone.ink; path: broken.modelData.locked ? Icons.lock : Icons.drive }
                    PageText { x: 72; width: parent.width - 180; anchors.verticalCenter: parent.verticalCenter; strong: true; text: (broken.modelData.name || "Volume") + " (" + broken.modelData.letter + (broken.modelData.locked ? ":) is locked" : ":) cannot be opened") }
                    PageButton { visible: broken.modelData.locked; anchors { right: gone.left; rightMargin: 8; verticalCenter: parent.verticalCenter } enabled: Computer.changing === ""; blue: true; name: "Open"; onUsed: unlock.askVolume(broken.modelData.letter, (broken.modelData.name || "Volume") + " (" + broken.modelData.letter + ":)") }
                    PageButton { id: gone; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } enabled: Computer.changing === ""; name: "Remove"; onUsed: ask.show("Remove this volume?", "Everything on it is erased. This cannot be undone.", [{ name: "Remove", go: () => Computer.change(["remove", Computer.layout.mark, broken.modelData.letter]) }, { name: "Keep", blue: true }]) }
                }
            }
            Repeater {
                model: win.pieces.filter(p => p.kind === "free")
                Item {
                    id: room
                    required property var modelData
                    readonly property var near: win.before(modelData)
                    width: cards.width; height: 52
                    Rectangle { anchors.fill: parent; radius: 13; color: "transparent"; border { width: 1; color: Tone.line } }
                    PageText { x: 72; anchors.verticalCenter: parent.verticalCenter; strong: true; text: "Free, " + folder.sizeWord(room.modelData.size) }
                    Row {
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        PageButton { visible: room.near !== null; enabled: Computer.changing === ""; name: "Add to " + (room.near?.letter ?? "") + ":"; onUsed: Computer.change(["size", Computer.layout.mark, room.near.letter, Math.round(room.near.most).toString()]) }
                        PageButton { visible: room.modelData.size >= 5e9; enabled: Computer.changing === ""; name: "New volume"; onUsed: volume.make(room.modelData.from, room.modelData.size) }
                    }
                }
            }
            Repeater { model: Computer.disks.filter(d => !d.letter); DiskCard {} } // the drives of Windows and others, and what is plugged in
        }
    }

    // ---- Quick Look
    FocusScope {
        id: look
        property string path
        property string text
        readonly property var about: path ? folder.about(path) : ({})
        function show(p: string): bool {
            if (!p || folder.isFolder(p)) return false;
            path = p; text = folder.about(p).photo ? "" : folder.peek(p); forceActiveFocus();
            return true;
        }
        function shut(): void { if (!path) return; path = ""; desk.forceActiveFocus() }
        function step(n: int): void { let k = folder.at; do k += n; while (k >= 0 && k < folder.count && folder.get(k).folder); if (k < 0 || k >= folder.count) return; folder.pick(k); show(folder.get(k).path); }
        anchors.fill: parent
        visible: path !== ""
        z: 4
        Keys.onPressed: event => { event.accepted = true; if ([Qt.Key_Space, Qt.Key_Escape].includes(event.key)) shut(); else if ([Qt.Key_Right, Qt.Key_Down].includes(event.key)) step(1); else if ([Qt.Key_Left, Qt.Key_Up].includes(event.key)) step(-1); else if ([Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { const p = path; shut(); win.open(p); } }
        Rectangle { anchors.fill: parent; radius: 13; color: Tone.night ? (Look.black || Tone.clear ? "#101218" : "#0a1c32") : (Look.black ? "#eef2f6" : "#ecf8ff") }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: look.shut(); onWheel: wheel => wheel.accepted = true }
        FileArt { visible: look.text === ""; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 18; bottom: sayName.top; bottomMargin: 10 } width: Math.min(parent.width - 40, look.about.photo ? 4000 : height); picture: look.about.picture ?? ""; path: look.path; photo: look.about.photo ?? false; patient: true }
        Rectangle {
            visible: look.text !== ""
            anchors { fill: parent; margins: 14; bottomMargin: 44 }
            radius: 10
            color: Tone.night ? Qt.rgba(1, 1, 1, 0.06) : "white"
            border { width: 1; color: Tone.line }
            Flickable {
                id: sheet
                anchors { fill: parent; margins: 12 }
                contentHeight: words.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                PageText { id: words; width: sheet.width; text: look.text; font.family: /code/.test(look.about.picture ?? "") ? "Adwaita Mono" : "Inter Variable" }
            }
            ScrollMark { view: sheet }
        }
        PageText { id: sayName; anchors { bottom: parent.bottom; bottomMargin: 12; horizontalCenter: parent.horizontalCenter } width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle; wrapMode: Text.NoWrap; size: 15; strong: true; text: look.about.name ?? "" }
    }

    // ---- A short word when something went wrong
    Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 }
        visible: win.note !== ""
        z: 5
        width: Math.min(parent.width - 30, sayNote.implicitWidth + 36); height: sayNote.height + 18
        radius: Math.min(height / 2, 17)
        color: Tone.night ? "#f22a3442" : "#f2123a5c"
        PageText { id: sayNote; anchors.centerIn: parent; width: Math.min(implicitWidth, win.pane.width - 66); color: "white"; text: win.note }
        MouseArea { anchors.fill: parent; onClicked: win.note = "" }
    }
    Acts { id: menu; parent: win.contentItem }
    Ask { id: ask; parent: win.contentItem; onAsked: Own.toFront() }
    NetAsk { id: who; parent: win.contentItem; onAsked: Own.toFront(); onAnswered: (user, password) => net.answered(user, password); onRefused: net.doing = "" }
    Unlock { id: unlock; parent: win.contentItem; onAsked: Own.toFront() }
    PackSheet { id: inside; parent: win.contentItem; tell: n => folder.sizeWord(n); onAsked: Own.toFront(); onWanted: names => win.unpack(file, names); onShowed: file => { if (!Computer.open(file)) win.say("No app here can open this kind of file."); } onSaid: problem => win.say(problem) }
    VolumeSheet { id: volume; parent: win.contentItem; tell: n => folder.sizeWord(n) }
}
