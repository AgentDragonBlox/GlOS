pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// What was copied lately, newest first, and pasting: glos-clips keeps it.
Singleton {
    id: copied
    property var all: [] // { id, kind: "txt" or "png", pinned, at, path, text }
    readonly property bool keeps: Settings.all.clips ?? true
    onKeepsChanged: if (!keeps) empty(true)

    function take(line: string): void {
        let one;
        try { one = JSON.parse(line); } catch (e) { return; }
        const rest = all.filter(c => c.id !== one.id), place = rest.findIndex(c => c.at <= one.at); // not sort(): Qt's mixes up what is equal
        rest.splice(place < 0 ? rest.length : place, 0, one);
        let kept = 0;
        all = rest.filter(c => c.pinned || ++kept <= 40);
    }
    function run(...words): void { Quickshell.execDetached(["/usr/lib/glos/glos-clips", ...words]) }
    function pin(one: var): void { run(one.pinned ? "unpin" : "pin", one.id); all = all.map(c => c.id === one.id ? Object.assign({}, c, { pinned: !c.pinned }) : c); refresh.restart(); }
    function drop(one: var): void { run("drop", one.id); all = all.filter(c => c.id !== one.id); }
    function empty(whole: bool): void { run("empty"); all = all.filter(c => c.pinned); }

    // Puts it into the app that is in use, once the menu has gone and the app has the keyboard again.
    function paste(one: var): void { set.command = ["/usr/lib/glos/glos-clips", "use", one.id]; set.running = true; }
    function write(words: string): void { set.command = ["wl-copy", "--sensitive", "--", words]; back.id = all[0]?.id ?? ""; set.running = true; }
    readonly property bool terminal: /terminal|konsole|kitty|foot|alacritty|wezterm|ghostty|ptyxis/i.test(Windows.all.find(w => w.activated)?.appId ?? "")
    Process { id: set; onExited: code => { if (code === 0) push.restart(); } }
    Timer { id: push; interval: 170; onTriggered: { hands.press(47, copied.terminal, true); if (back.id) back.restart(); } } // V, with Ctrl
    Timer { id: back; property string id; interval: 500; onTriggered: { copied.run("use", id); id = ""; } } // what was copied before an emoji was written
    Typist { id: hands; layout: Boards.now }

    Process { id: refresh; running: true; command: ["/usr/lib/glos/glos-clips", "list"]; stdout: SplitParser { onRead: line => copied.take(line) } function restart() { running = true } }
    Process { running: copied.keeps; command: ["/usr/lib/glos/glos-clips", "watch"]; stdout: SplitParser { onRead: line => copied.take(line) } }
}
