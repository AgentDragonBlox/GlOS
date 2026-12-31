pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// The second copy of somebody's files, which glos-backup keeps on another drive. Here is how it stands.
Singleton {
    id: backup
    property string drive: "" // its number, or nothing when there is no backup
    property string name: ""
    property double last: 0 // when, in seconds
    property int missed: 0 // files that could not be kept
    property string at: "" // where the drive is, when it is there
    property string folder: ""
    property string state: "" // "", "going", "back", "done", "returned", "away", "full", "stopped" or "failed"
    property int part: 0 // of 100
    property string words: ""
    readonly property bool busy: state === "going" || state === "back"

    function look(): void { how.running = true }
    function run(): void { Quickshell.execDetached(["/usr/lib/glos/glos-backup", "run", "now"]) }
    function when(at: double): string {
        if (!at) return "Not yet";
        const d = new Date(at * 1000), days = Math.round((new Date().setHours(0, 0, 0, 0) - new Date(d).setHours(0, 0, 0, 0)) / 86400000);
        return (days === 0 ? "Today" : days === 1 ? "Yesterday" : Qt.formatDate(d, "d MMMM")) + ", " + When.time(d);
    }
    Process {
        id: how
        running: true
        command: ["/usr/lib/glos/glos-backup", "state"]
        stdout: StdioCollector {
            onStreamFinished: {
                const is = {};
                for (const l of text.split("\n")) { const i = l.indexOf("="); if (i > 0) is[l.slice(0, i)] = l.slice(i + 1); }
                backup.drive = is.drive ?? ""; backup.name = is.name ?? ""; backup.last = Number(is.last ?? 0); backup.missed = Number(is.missed ?? 0); backup.at = is.at ?? ""; backup.folder = is.folder ?? "";
            }
        }
    }
    FileView {
        id: told
        path: (Quickshell.env("XDG_RUNTIME_DIR") ?? "") + "/glos-backup"; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoadFailed: backup.state = ""
        onLoaded: {
            const [what, ...rest] = text().trim().split(" "), was = backup.state;
            backup.words = rest.join(" ");
            if (what === "going" || what === "back") backup.part = Number(rest[0]) || 0;
            backup.state = what;
            if (was !== what) backup.look();
        }
    }
    Timer { interval: 4000; running: backup.state === ""; repeat: true; onTriggered: told.reload() } // a file that was not there yet cannot be watched
}
