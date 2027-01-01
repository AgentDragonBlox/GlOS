pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Every app: the ones of GlOS first, then whatever else is installed.
Singleton {
    id: apps

    // 'run' starts it.
    readonly property var ours: [
        { name: "Files", icon: "files", hue: "#ffbe28", ids: ["glos-files"], run: ["glos-files"], words: "folders explorer", does: "Folders and files" },
        { name: "Firefox", theme: "firefox", hue: "#ff9a3c", ids: ["firefox"], run: ["firefox"], words: "internet web browser", does: "Browsing the web" },
        { name: "Terminal", icon: "terminal", hue: "#6e96cd", ids: ["glos-terminal"], run: ["glos-terminal"], words: "command line console shell", does: "Typing commands" },
        { name: "Settings", icon: "settings", hue: "#96bee1", ids: ["glos-settings"], run: ["glos-settings"], words: "preferences control panel", does: "Changing GlOS" },
        { name: "Calendar", icon: "calendar", hue: "#ff685c", ids: ["glos-calendar"], run: ["glos-calendar"], words: "date events diary", does: "Dates and events" },
        { name: "System monitor", icon: "monitor", hue: "#2dd787", ids: ["glos-monitor"], run: ["glos-monitor"], words: "task manager memory processor", does: "Speed and memory" },
        { name: "Calculator", icon: "calculator", hue: "#7d9bd7", ids: ["glos-calculator"], run: ["glos-calculator"], words: "sum maths", does: "Quick sums" },
        { name: "Scan", icon: "scan", hue: "#37c8ee", ids: ["glos-scan"], run: ["glos-scan"], words: "scanner copy paper document", does: "Scanning paper" },
        { name: "App store", icon: "store", hue: "#23a0ff", ids: ["io.github.kolunmi.Bazaar"], run: ["/usr/lib/glos/glos-store"], words: "install software download bazaar flathub flatpak", does: "Getting new apps" },
        { name: "Help", icon: "help", hue: "#2fb4ea", ids: ["glos-help"], run: ["glos-settings", "Help"], words: "questions answers manual support how learn problem", does: "Questions and answers" },
        { name: "Steam", theme: "steam", hue: "#6ea8e6", ids: ["steam"], run: ["steam"], words: "play games proton", does: "Playing games" }
    ].filter(a => a.name !== "Steam" || steamHere).map(a => Object.assign(a, { key: a.ids[0] }))
    // Steam can be uninstalled, and its button goes with it. Until the list of apps is there, it counts as installed.
    readonly property bool steamHere: !DesktopEntries.applications.values.length || DesktopEntries.applications.values.some(e => e.id === "steam")

    // ---- What the person keeps on the taskbar and in the start menu, by the first id of each app. Without a choice of theirs, our own.
    // Something that was uninstalled stays in the list, so it is back in its place when it is installed again.
    readonly property var barKeys: Settings.all.barPins ?? ["glos-files", "firefox", "glos-terminal", "glos-settings", "glos-calendar", "glos-monitor", "glos-calculator", "io.github.kolunmi.Bazaar", "steam"]
    readonly property var startKeys: Settings.all.startPins ?? ["glos-files", "firefox", "glos-terminal", "glos-calendar", "glos-calculator", "glos-monitor", "io.github.kolunmi.Bazaar", "steam"]
    readonly property var bar: barKeys.map(byKey).filter(a => a)
    readonly property var pins: startKeys.map(byKey).filter(a => a)
    function byKey(key) { const same = a => a.key === key; return ours.find(same) ?? others.find(same) ?? folders.find(same) }

    // ---- App folders. The person makes them, names them and fills them. One acts like an app: it can be pinned, and lie on the desktop.
    readonly property var kept: Settings.all.appFolders ?? [] // { id, name, apps: the first id of each }
    readonly property var folders: kept.map(f => {
        const key = "folder:" + f.id, same = k => a => a.key === k;
        return { name: f.name, folder: f.id, key: key, ids: [key], hue: "#a8d8f8", keys: f.apps, inside: f.apps.map(k => ours.find(same(k)) ?? others.find(same(k))).filter(a => a), words: "folder", does: "Folder of apps" };
    })
    function change(folder: var, to: var): void { Settings.set("appFolders", kept.map(f => f.id === folder.folder ? Object.assign({}, f, to) : f)) }
    function nameFolder(folder: var, name: string): void { if (folder && name.trim() && name.trim() !== folder.name) change(folder, { name: name.trim() }) }
    function sort(folder: var, app: var, into: bool): void { const rest = folder.keys.filter(k => k !== app.key); change(folder, { apps: into ? [...rest, app.key] : rest }) }
    function lay(folder: var, down: bool): void { const kind = "folder-" + folder.folder; if (down) Shelf.add(kind, null); else Shelf.remove(kind) }
    // Makes one, puts it on the desktop, and opens it to be named and filled.
    function newFolder(app: var, at: var): void {
        const id = Date.now().toString(36), names = kept.map(f => f.name);
        let name = "New folder";
        for (let n = 2; names.includes(name); n++) name = "New folder " + n;
        Settings.set("appFolders", [...kept, { id: id, name: name, apps: app ? [app.key] : [] }]);
        Shelf.add("folder-" + id, at);
        Desk.showFolder(id, true);
    }
    function dropFolder(folder: var): void {
        Shelf.remove("folder-" + folder.folder);
        for (const [pins, keys] of [["barPins", barKeys], ["startPins", startKeys]])
            if (keys.includes(folder.key)) Settings.set(pins, keys.filter(k => k !== folder.key));
        Settings.set("appFolders", kept.filter(f => f.id !== folder.folder));
    }
    // The folders an app could be in, for the menus.
    function folderRows(app: var): var {
        return [...folders.map(f => ({ name: f.name, app: f, tick: f.keys.includes(app.key), pin: () => sort(f, app, !f.keys.includes(app.key)) })), { name: "New folder", path: Icons.plus, pin: () => newFolder(app, null) }];
    }
    function onBar(app: var): bool { return barKeys.includes(app?.key) }
    function onStart(app: var): bool { return startKeys.includes(app?.key) }
    function canPin(app: var): bool { return !!app && !!byKey(app.key) } // not a single game of Steam, or a window nobody knows
    function pinBar(app: var, on: bool): void { const key = app.key, rest = barKeys.filter(k => k !== key); Settings.set("barPins", on ? [...rest, key] : rest) }
    function pinStart(app: var, on: bool): void { const key = app.key, rest = startKeys.filter(k => k !== key); Settings.set("startPins", on ? [...rest, key] : rest) }
    // Puts a pinned app where another one is now.
    function moveBar(app: var, there: var): void {
        const key = app.key, to = barKeys.indexOf(there.key), next = barKeys.filter(k => k !== key);
        next.splice(to, 0, key);
        Settings.set("barPins", next);
    }
    function pinRows(app: var): var {
        return !canPin(app) ? [] : [{ name: onBar(app) ? "Unpin from taskbar" : "Pin to taskbar", path: onBar(app) ? Icons.unpin : Icons.pin, pin: () => pinBar(app, !onBar(app)) },
            { name: onStart(app) ? "Unpin from start menu" : "Pin to start menu", path: onStart(app) ? Icons.unpin : Icons.pin, pin: () => pinStart(app, !onStart(app)) },
            ...(!app.folder ? [{ name: "Put in a folder", path: Icons.grid, folders: true }] : [
                { name: "Show on desktop", path: Icons.screen, tick: Shelf.has("folder-" + app.folder), pin: () => lay(app, !Shelf.has("folder-" + app.folder)) },
                { name: "Remove folder, keep apps", path: Icons.bin, pin: () => dropFolder(app) }])];
    }

    // Parts of other programs that show up as apps, but are of no use on their own.
    readonly property var parts: ["cmake-gui", "qv4l2", "qvidcap", "bssh", "bvnc", "avahi-discover", "assistant", "designer", "linguist", "qdbusviewer", "org.quickshell", "xgps", "xgpsspeed", "lstopo", "qt6ct", "mpv", "cups", "hplip", "hp-uiscan", "orca", "org.gnome.Orca", "org.kde.kdeconnect.app", "org.kde.kdeconnect.daemon", "org.kde.kdeconnect.handler", "org.kde.kdeconnect.nonplasma", "org.kde.kdeconnect.sms"]
    readonly property var others: DesktopEntries.applications.values
        .filter(e => !e.noDisplay && !parts.includes(e.id) && !ours.some(a => a.ids.includes(e.id)))
        .map(e => ({ name: e.name, theme: e.icon, hue: "#8cc8f0", key: e.id, ids: [e.id, e.startupClass].filter(x => x), entry: e, words: [e.genericName, ...e.keywords].join(" "), does: e.genericName || e.comment }))
    readonly property var all: [...ours, ...others].sort((a, b) => a.name.localeCompare(b.name))

    function named(name) { return ours.find(a => a.name === name) }
    // The app a window belongs to.
    function of(id) {
        if (id === "soffice") id = "libreoffice-startcenter"; // its small windows
        const same = a => a.ids.some(x => x.toLowerCase() === id.toLowerCase());
        const known = ours.find(same) ?? others.find(same);
        if (known) return known;
        // Steam numbers its games. The window knows the name, and Steam keeps the picture.
        if (/^steam_app_\d+$/.test(id)) {
            const picture = id.replace("app", "icon");
            return { name: ToplevelManager.toplevels.values.find(w => w.appId === id)?.title || "Game", theme: Quickshell.iconPath(picture, true) ? picture : "steam", hue: "#8ca0eb", key: id, ids: [id] };
        }
        // Some Windows installers carry on as a second program, foo.tmp instead of foo.exe.
        if (/\.tmp$/i.test(id)) id = id.replace(/\.tmp$/i, ".exe");
        const entry = id ? DesktopEntries.heuristicLookup(id) : null; // a window without a name of its own is not guessed at
        const mine = entry ? ours.find(a => a.ids.includes(entry.id)) : null;
        if (mine) return mine;
        if (!entry && /\.exe$/i.test(id)) return { name: ToplevelManager.toplevels.values.find(w => w.appId === id)?.title || "Windows app", theme: "glos-windows-app", hue: "#8cc8f0", key: id, ids: [id] };
        return { name: entry?.name ?? (id || "App"), theme: entry?.icon ?? "", hue: "#8cc8f0", key: id, ids: [id], entry: entry };
    }
    // The picture of an app that is not one of ours.
    // Icons in SVG are drawn beforehand: Qt leaves out some of what they can hold.
    property var drawn: []
    Process {
        id: draw
        running: true
        command: ["/usr/lib/glos/glos-icons"]
        stdout: StdioCollector { onStreamFinished: apps.drawn = text.split("\n").filter(n => n) }
    }
    onOthersChanged: drawPace.restart()
    Timer { id: drawPace; interval: 500; onTriggered: draw.running = true }
    function picture(app: var): string { return (drawn.includes(app?.theme) ? "file://" + Quickshell.env("HOME") + "/.cache/glos/icons/" + app.theme + ".png" : app?.theme ? Quickshell.iconPath(app.theme, true) : "") || Qt.resolvedUrl("icons/pic-file-other.png").toString() }

    function open(app: var): void {
        if (app.folder) { Desk.showFolder(app.folder, false); return; }
        Desk.close();
        if (app.run) {
            note(app);
            if (app.name === "Steam") steam.running = true;
            Desk.opening(app.ids?.[0] ?? app.name);
            Quickshell.execDetached(app.run);
        } else if (app.entry) {
            note(app);
            Desk.opening(app.entry.id);
            app.entry.execute();
        } else {
            soon(app.name, app.icon);
        }
    }
    function settings(page: string): void { Desk.close(); note(named("Settings")); Quickshell.execDetached(["glos-settings", page]) }
    function uninstall(id: string): void { Desk.close(); note(named("Settings")); Quickshell.execDetached(["glos-settings", "Apps", id]) } // Settings asks first
    function emptyTrash(): void { Desk.close(); note(named("Files")); Quickshell.execDetached(["glos-files", "--empty"]) } // Files asks first
    // From the desktop to the trash, where it can be put back.
    function throwAway(path: string, name: string): void { Quickshell.execDetached(["sh", "-c", 'gio trash -- "$1" || notify-send -a GlOS "\u201c$2\u201d could not be moved to the trash"', "trash", path, name]) }
    // Steam says nothing while it fetches itself the first time, which can take minutes.
    Process {
        id: steam
        command: ["sh", "-c", 'test -d "$HOME/.local/share/Steam/ubuntu12_64" || pgrep -x steam']
        onExited: code => { if (code) Notices.tell("Getting Steam ready", "The first time, it downloads about 1 GB. Steam opens by itself when that is done.", "", "fetch"); }
    }
    function soon(name: string, icon: string): void { Notices.tell(name + " is not here yet", "It will be added in a later stage of GlOS.", icon, "") }
    function openPath(path: string, folder: bool): void {
        Desk.close();
        Desk.opening("");
        if (folder) note(named("Files"));
        else if (path.endsWith(".desktop")) { Quickshell.execDetached(["/usr/lib/glos/glos-link", path]); return; }
        // gio knows more kinds of files than xdg-open, which gives those it does not know to Firefox.
        Quickshell.execDetached(folder ? ["glos-files", path] : ["gio", "open", path]);
    }

    // ---- When each app was last opened, for search. Kept apart from the settings.
    property var opened: ({})
    function note(app: var): void {
        const next = Object.assign({}, opened);
        next[app.name] = Date.now();
        opened = next;
        file.setText(JSON.stringify(next));
    }
    function lastOpened(app: var): string {
        const at = opened[app.name];
        if (!at) return "Not yet";
        const days = Math.round((new Date().setHours(0, 0, 0, 0) - new Date(at).setHours(0, 0, 0, 0)) / 86400000);
        return days <= 0 ? "Today" : days === 1 ? "Yesterday" : days < 7 ? Qt.formatDate(new Date(at), "dddd") : Qt.formatDate(new Date(at), "d MMMM");
    }
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/glos/opened.json"
        printErrors: false
        blockLoading: true
        onLoaded: { try { apps.opened = JSON.parse(text()); } catch (e) {} }
    }
}
