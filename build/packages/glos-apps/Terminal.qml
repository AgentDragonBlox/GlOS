import GlOS
import QtCore
import QtQuick

// Terminal: a real one, that explains each command in plain words while you type it.
AppWindow {
    id: win

    // A program may name the window. The shell's own "name@computer:folder" is left out, the folder says it better.
    title: (shell?.title && !/^\S+@\S+:/.test(shell.title) ? shell.title : place) + " \u2013 Terminal"
    width: 720; height: 459
    minimumWidth: 450; minimumHeight: 300
    visible: true
    smoke: Look.dim // light glass by day, except in Black
    dense: true
    readonly property bool thin: width < 600
    readonly property bool low: height < 420
    readonly property bool help: helping && !thin
    readonly property bool bar: Settings.all.termBar ?? true
    property bool helping: false
    paneLeft: help ? 196 : 10
    paneBottom: bar ? (low ? 46 : 58) : 10

    // ---- Tabs, each with a shell of its own
    property int tab: 0
    property int made: 0
    ListModel { id: tabs }
    readonly property Term shell: { made; tabs.count; return screens.itemAt(tab) }
    function add(folder: string, command: string, hello = false): void { tabs.append({ folder: folder, command: command, hello: hello }); tab = tabs.count - 1; made++; shell?.forceActiveFocus() }
    function shut(n: int): void {
        if (tabs.count < 2) { sure = true; win.close(); return; }
        tabs.remove(n);
        tab = Math.max(0, Math.min(tabs.count - 1, tab - (n < tab ? 1 : 0)));
        made++;
        shell?.forceActiveFocus();
    }
    function askShut(n: int): void {
        const it = screens.itemAt(n);
        if (it?.busy()) ask.show("\u201c" + (it.running.split(" ")[0] || "A program") + "\u201d is still running", "Closing the tab stops it.", [{ name: "Close anyway", go: () => win.shut(n) }, { name: "Keep it open", blue: true }]);
        else shut(n);
    }
    property bool sure: false
    onClosing: close => {
        const busy = [];
        for (let n = 0; n < tabs.count; n++) if (screens.itemAt(n)?.busy()) busy.push(screens.itemAt(n).running.split(" ")[0] || "a program");
        if (sure || !busy.length) return;
        close.accepted = false;
        ask.show(busy.length === 1 ? "\u201c" + busy[0] + "\u201d is still running" : busy.length + " programs are still running", "Closing the window stops " + (busy.length === 1 ? "it." : "them."), [{ name: "Close anyway", go: () => { win.sure = true; win.close(); } }, { name: "Keep it open", blue: true }]);
    }
    Component.onCompleted: {
        const said = Qt.application.arguments.slice(1);
        const run = said[0] === "-e" ? said.slice(1).map(w => /^[\w.\/:=@%+-]+$/.test(w) ? w : "'" + w.replace(/'/g, "'\\''") + "'").join(" ") : "";
        old = Shells.history();
        add(run || !said[0] ? home : said[0], run, !run); // the first one opens with a look around
    }

    // ---- Words about where we are and what is typed
    readonly property string home: Mover.paths([StandardPaths.writableLocation(StandardPaths.HomeLocation)])[0] ?? ""
    readonly property string at: shell?.folder ?? home
    function name(path: string): string { return path === home ? "Home" : path.split("/").pop() || "The whole disk" }
    readonly property string place: name(at)
    readonly property string typed: shell?.typed ?? ""
    readonly property string running: shell?.running ?? ""
    readonly property var about: {
        if (running) { const k = Know.tell(running); return [k ? k[0] : running.split(" ")[0], shell.full ? "It uses the whole screen until you close it." : "Working. You can stop it."]; }
        if (!typed.trim()) return null;
        const first = typed.trim().split(/\s+/)[0];
        return Know.tell(typed) ?? (Shells.exists(first) ? [first, "A program on this computer."] : ["Not a command yet", shell.ending ? "Press Tab to finish the word." : "Type help to see where to start."]);
    }
    property var old: [] // what was typed before, the newest first
    function finish(): string { // a grey ending, from what you typed before, what there is, and the names in this folder
        const t = typed;
        if (!t.trim() || !shell?.atEnd || /\s$/.test(t) && !/^(cd|cat|ls|nano|python3?|glos) $/.test(t)) return "";
        const verb = /^(sudo )?(cd|cat|ls|less|nano|vim|python3?|cp|mv|rm|bash|sh|xdg-open) (.*)$/.exec(t);
        const before = old.find(l => l.startsWith(t) && l !== t && !(verb && verb[2] === "cd"));
        if (before) return before.slice(t.length);
        if (verb && verb[2] !== "rm") return Shells.complete(at, verb[3], verb[2] === "cd" ? "folders" : /^python/.test(verb[2]) ? "py" : "");
        if (verb) return "";
        const known = [...Object.keys(Know.deeper).filter(k => k.startsWith("glos ")), ...Object.keys(Know.all)].find(k => k.startsWith(t) && k !== t);
        return known ? known.slice(t.length) : "";
    }
    readonly property string look: folder.amount(at)
    Folder { id: folder; path: win.at }

    // ---- The row on top
    readonly property var handy: [["Update GlOS", "glos update"], ["Get an app", "glos install "], ["What takes up space", "glos space"], ["About this computer", "glos info"], ["Look in this folder", "ls"], ["Open a folder", "cd "], ["Make a folder", "mkdir "], ["Run a Python file", "python "]]
    function size(by: real): void { Settings.set("termSize", Math.max(10.5, Math.min(27, (Settings.all.termSize ?? 13.5) + by))) }

    Shortcut { sequences: ["Ctrl+Shift+T"]; onActivated: win.add(win.at, "") }
    Shortcut { sequences: ["Ctrl+Shift+W"]; onActivated: win.askShut(win.tab) }
    Shortcut { sequences: ["Ctrl+Shift+N"]; onActivated: Computer.start(["glos-terminal", win.at]) }
    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; enabled: tabs.count > 1; onActivated: { win.tab = (win.tab + 1) % tabs.count; win.shell.forceActiveFocus() } }
    Shortcut { sequences: ["Ctrl+Shift+Tab", "Ctrl+PgUp"]; enabled: tabs.count > 1; onActivated: { win.tab = (win.tab + tabs.count - 1) % tabs.count; win.shell.forceActiveFocus() } }
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: win.size(1.5) }
    Shortcut { sequences: ["Ctrl+-"]; onActivated: win.size(-1.5) }
    Shortcut { sequences: ["Ctrl+0"]; onActivated: Settings.set("termSize", 13.5) }

    frame: [
        BackButton { x: 12; y: 9; name: "New tab"; path: Icons.plus; thick: 3; onUsed: win.add(win.at, "") },
        Row {
            x: 56; y: 11
            spacing: 4
            Repeater {
                model: tabs
                Item {
                    id: leaf
                    required property int index
                    readonly property Term its: { win.made; return screens.itemAt(index) }
                    readonly property bool many: tabs.count > 1
                    readonly property string at: its?.folder ?? win.home
                    width: Math.min(38 + word.implicitWidth + (many ? 30 : 15), (win.width - 56 - 190) / tabs.count - 4); height: 30
                    Slab { anchors.fill: parent; radius: 15; visible: leaf.index === win.tab; high: Tone.field; dent: Qt.vector3d(1, 3, 0.22) }
                    Press {
                        anchors.fill: parent
                        activeFocusOnTab: false
                        name: leaf.its?.running ? leaf.its.running.split(" ")[0] : win.name(leaf.at)
                        onUsed: { win.tab = leaf.index; win.shell.forceActiveFocus() }
                        Image { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 21; height: 21; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(64, 64); source: "file:///usr/share/glos/shell/icons/pic-" + (folder.about(leaf.at).picture || "folder-blue") + ".png" }
                        GlassText { id: word; x: 38; width: parent.width - 38 - (leaf.many ? 28 : 12); height: 30; weight: Font.DemiBold; text: parent.name; elide: Text.ElideMiddle }
                    }
                    GlassKey { visible: leaf.many; activeFocusOnTab: false; x: parent.width - 26; y: 4; width: 22; height: 22; size: 10; thick: 2.6; name: "Close tab " + win.name(leaf.at); path: Icons.cross; onUsed: win.askShut(leaf.index) }
                }
            }
        },
        GlassKey { visible: !win.thin; x: win.width - 180; y: 11; activeFocusOnTab: false; name: "Handy commands"; size: 17; thick: 1.9; path: Icons.book; onUsed: { win.helping = !win.helping; win.shell.forceActiveFocus() } },
        GlassKey {
            x: win.width - 150; y: 11; activeFocusOnTab: false; name: "More"; size: 18; thick: 3.4; path: Icons.more
            onUsed: menu.show([{ name: "Handy commands", off: win.thin, tick: win.help, go: () => win.helping = !win.helping }, { name: "Details bar", tick: win.bar, go: () => Settings.set("termBar", !win.bar) }, { name: "Bigger text", key: "Ctrl+Plus", line: true, go: () => win.size(1.5) }, { name: "Smaller text", key: "Ctrl+Minus", go: () => win.size(-1.5) }, { name: "Clear the screen", line: true, go: () => win.shell.wipe() }], win.width - 266, 47)
        },
        // ---- Handy commands
        Flickable {
            visible: win.help
            x: 10; y: 52
            width: 176; height: win.height - 62
            contentHeight: list.height
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Column {
                id: list
                spacing: 2
                Repeater {
                    model: win.handy
                    Press {
                        id: one
                        required property var modelData
                        width: 176; height: 44
                        activeFocusOnTab: false
                        name: modelData[0]
                        onUsed: win.shell.fill(modelData[1])
                        Slab { anchors.fill: parent; radius: 11; visible: one.lit || (win.typed !== "" && win.typed.startsWith(one.modelData[1])); high: one.lit ? Qt.rgba(1, 1, 1, Look.dim ? 0.12 : 0.3) : Tone.plate; lit: Qt.vector3d(1, 0, 0.6) }
                        GlassText { x: 11; y: 5; width: 154; height: 17; weight: Font.DemiBold; text: one.name }
                        GlassText { x: 11; y: 22; width: 154; height: 17; size: 12; font.family: "Adwaita Mono"; text: one.modelData[1] }
                    }
                }
            }
        },
        // ---- What the command does
        Item {
            visible: win.bar
            x: win.help ? 196 : 14; y: win.height - win.paneBottom
            width: win.width - x - 10; height: win.paneBottom
            Image { id: art; anchors.verticalCenter: parent.verticalCenter; width: win.low ? 32 : 45; height: win.low ? 30 : 42; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(128, 128); mipmap: true; source: "file:///usr/share/glos/shell/icons/" + (win.about ? "icon-terminal" : "pic-" + (folder.about(win.at).picture || "folder-blue")) + ".png" }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: art.width + 10; width: go.x - x - 10
                Row {
                    spacing: 6
                    Glyph { visible: win.about?.[2] === "careful"; anchors.verticalCenter: parent.verticalCenter; size: 15; thick: 2.4; color: Look.dim ? "#ffd166" : "#a34700"; path: Icons.warn }
                    GlassText { height: 18; size: win.low ? 13 : 14; weight: Font.DemiBold; text: win.about?.[0] ?? win.place }
                }
                GlassText { width: parent.width; height: 17; text: win.about?.[1] ?? win.look }
            }
            GlassButton {
                id: go
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                activeFocusOnTab: false
                blue: win.about !== null && !win.running
                width: win.about ? 78 : implicitText.implicitWidth + 28
                name: win.running ? "Stop" : win.about ? "Run" : "Open in Files"
                visible: !(win.shell?.full ?? false)
                onUsed: { if (win.running) win.shell.stop(); else if (win.about) win.shell.send("\r"); else Computer.start(["glos-files", win.at]); win.shell.forceActiveFocus() }
                GlassText { id: implicitText; visible: false; weight: Font.DemiBold; text: "Open in Files" }
            }
        }
    ]

    Repeater {
        id: screens
        model: tabs
        Term {
            id: screen
            required property int index
            required property string command
            required property bool hello
            required folder
            anchors.fill: parent
            visible: index === win.tab
            light: !Look.dim
            letters: (Settings.all.termSize ?? 13.5) * Tone.text
            onTypedChanged: later.restart()
            onStateChanged: later.restart()
            Timer { id: later; interval: 40; onTriggered: if (screen.index === win.tab) screen.ending = win.finish() }
            onEnded: win.shut(index)
            onBell: if (!rang.running) { rang.start(); Computer.start(["/usr/lib/glos/glos-sound", "no"]); }
            Timer { id: rang; interval: 900 } // a key that is held down rings once, not thirty times a second
            onDid: line => { if (line.trim()) win.old = [line, ...win.old.filter(l => l !== line)].slice(0, 1000) }
            onLettersChanged: if (Math.abs(letters / Tone.text - (Settings.all.termSize ?? 13.5)) > 0.1) { const s = letters / Tone.text; Settings.set("termSize", s); letters = Qt.binding(() => (Settings.all.termSize ?? 13.5) * Tone.text) }
            onMenuWanted: (x, y) => {
                const p = mapToItem(menu, x, y), link = linkAt(x, y);
                menu.show([{ name: "Open the link", off: !link, go: () => Computer.start(["xdg-open", link]) }, { name: "Copy", key: "Ctrl+Shift+C", off: !chosen, go: () => copy() }, { name: "Paste", key: "Ctrl+V", go: () => pasteHeld() }, { name: "Select all", key: "Ctrl+Shift+A", go: () => chooseAll() }, { name: "Clear the screen", line: true, go: () => wipe() }], p.x, p.y);
            }
            Component.onCompleted: Qt.callLater(() => { start(command, hello); if (visible) forceActiveFocus() })
            // Files dropped here become their names.
            DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onDropped: drop => { const paths = Mover.paths(drop.urls, drop.getDataAsString("application/x-glos-files")); if (!paths.length) return; drop.accept(Qt.CopyAction); screen.paste(paths.map(p => "'" + p.replace(/'/g, "'\\''") + "'").join(" ") + " "); screen.forceActiveFocus(); Own.toFront() } }
            ScrollMark { view: screen; visible: share < 0.999 && !screen.full }
        }
    }
    Acts { id: menu; parent: win.contentItem }
    Ask { id: ask; parent: win.contentItem; onAsked: Own.toFront() }
}
