pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// The firewall, which glos-system keeps up. Here: how it stands, and the wishes to change it.
Singleton {
    id: wall
    property bool on: true
    property var open: [] // { port, name }: who may be reached
    property string wrong: ""
    readonly property bool busy: work.running
    function change(...words): void { if (!work.running) { wrong = ""; work.command = ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "wall", ...words]; work.running = true; } }
    Process {
        id: work
        stderr: StdioCollector { id: said }
        onExited: code => { if (code !== 0 && code !== 126 && code !== 127) wall.wrong = said.text.trim().split("\n").pop() || "That did not work."; look.running = true; }
    }
    Process {
        id: look
        running: true
        command: ["/usr/lib/glos/glos-wall", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                wall.on = lines[0] !== "off";
                wall.open = lines.slice(1).filter(l => l).map(l => ({ port: l.split(" ")[0], name: l.slice(l.indexOf(" ") + 1) }));
            }
        }
    }
    FileView { path: "/etc/glos/wall"; watchChanges: true; printErrors: false; onFileChanged: look.running = true }
}
