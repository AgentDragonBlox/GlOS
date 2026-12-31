import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// When somebody on the network tries to reach an app here and the firewall keeps them out, its owner is asked once.
// Knocks at a door behind which nobody listens, which is most of them, are nobody's business.
Scope {
    id: knocks
    property var asked: ({}) // in this session
    Process {
        running: Wall.on
        command: ["journalctl", "-k", "-f", "-n0", "-o", "cat", "-g", "^glos-knock "]
        stdout: SplitParser {
            onRead: line => {
                const says = name => (line.match(new RegExp("\\b" + name + "=(\\S+)")) ?? [])[1] ?? "";
                const port = says("DPT") + "/" + says("PROTO").toLowerCase();
                if (!/^\d+\/(tcp|udp)$/.test(port) || knocks.asked[port] || (Settings.all.wallNo ?? []).includes(port) || who.running) return;
                knocks.asked[port] = true;
                who.port = port; who.from = says("SRC");
                who.command = ["ss", port.endsWith("tcp") ? "-Htlnp" : "-Hulnp", "sport = :" + port.split("/")[0]];
                who.running = true;
            }
        }
    }
    Process {
        id: who
        property string port
        property string from
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim() || !/(\*|0\.0\.0\.0|\[::\]|\d):\d+\s/.test(text)) return;
                const said = (/\(\("([^"]+)"/.exec(text) ?? [])[1] ?? "", app = Apps.all?.find(a => a.name.toLowerCase() === said.toLowerCase());
                const name = app?.name ?? (said ? said[0].toUpperCase() + said.slice(1) : "A program"), port = who.port;
                Notices.add({ title: "Let others reach " + name + "?", text: "A device at " + who.from + " is trying.", picture: "icons/set-shield.png", urgent: true, stay: 20000, go: () => Apps.settings("Privacy/Firewall"),
                    actions: [{ text: "Let in", invoke: () => Wall.change("open", port, name) }, { text: "Never", invoke: () => Settings.set("wallNo", [...(Settings.all.wallNo ?? []), port]) }] });
            }
        }
    }
}
