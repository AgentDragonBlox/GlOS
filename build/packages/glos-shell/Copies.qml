pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Earlier versions of GlOS, kept by glos-system. Here they are only listed, and one can be asked for.
Singleton {
    id: copies
    property var all: [] // { n, at (seconds), why }, newest first
    property int now: 0 // the one in use, or 0 for the newest GlOS
    property bool restart: false // one was chosen and starts next time
    property int going: 0 // the one being put back
    property string wrong: ""

    function when(copy: var): string {
        if (!copy) return "an earlier day";
        const d = new Date(copy.at * 1000), start = x => new Date(x.getFullYear(), x.getMonth(), x.getDate());
        const days = Math.round((start(new Date()) - start(d)) / 86400000);
        return (days === 0 ? "Today" : days === 1 ? "Yesterday" : days > 1 && days < 7 ? Qt.formatDate(d, "dddd") : Qt.formatDate(d, "d MMMM")) + ", " + Qt.formatTime(d, "HH:mm");
    }
    function back(n: int): void { if (!work.running) { going = n; wrong = ""; work.command = ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "back", String(n)]; work.running = true; } }

    function startAgain(): void { Quickshell.execDetached(["systemctl", "reboot"]) }

    FileView {
        path: "/run/glos/copies.json"; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let x;
            try { x = JSON.parse(text()); } catch (e) { return; }
            copies.all = x.copies ?? []; copies.restart = x.restart ?? false; copies.now = x.now ?? 0;
        }
    }
    Process {
        id: work
        stderr: StdioCollector { id: said }
        onExited: code => {
            copies.going = 0;
            if (code !== 0 && code !== 126 && code !== 127) copies.wrong = said.text.trim().split("\n").pop() || "It did not work. Nothing has changed.";
        }
    }
}
