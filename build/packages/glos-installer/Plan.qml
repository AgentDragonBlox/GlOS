pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// What the person chose so far, and the program that carries it out.
Singleton {
    id: plan

    property string at: Quickshell.env("GLOS_HELLO") ? "hello" : "steps" // hello, steps, run, done
    readonly property var steps: ["Net", "Keys", "Disk", "You", "Look", "Check"]
    readonly property var names: ["Internet", "Keyboard", "Disk", "You", "Look", "Check"]
    property int step: 0
    property int far: 0
    function go(to: int): void { step = to; far = Math.max(far, to) }
    readonly property bool ready: step === 1 ? zone !== "" : step === 2 ? disk !== null && way !== "" : step === 3 ? person.trim() !== "" && host !== "" && password.length >= least : step === 5 ? stick === "whole" && zone !== "" && disk !== null && way !== "" && password.length >= least : true

    // A stand-in can be named to try the window without touching a disk.
    readonly property var helper: Quickshell.env("GLOS_HELPER") ? [Quickshell.env("GLOS_HELPER")] : ["sudo", "-n", "/usr/lib/glos/glos-install"]

    // ---- Keyboard and time
    readonly property string keyboard: Settings.all.keyboard || "us"
    property var boards: []
    property string zone: ""
    property var zones: [] // { value, name, land, note, code, lat, lon }
    function angle(place: string, part: int): real { // "+5130-00007" or "+404251-0740023": degrees, minutes and maybe seconds
        const s = (place ?? "").match(/[+-]\d+/g)?.[part] ?? "+0", n = s.slice(1), d = n.length - (n.length > 5 ? 4 : 2);
        return (s[0] === "-" ? -1 : 1) * (Number(n.slice(0, d)) + Number(n.slice(d, d + 2)) / 60);
    }
    readonly property string town: zone.split("/").pop().replace(/_/g, " ")
    Process {
        running: true
        command: ["awk", "/^! /{part=$2;next} part==\"layout\"&&NF{k=$1;$1=\"\";print k\"\\t\"substr($0,2)} part==\"variant\"&&NF{k=$1;l=$2;sub(/:$/,\"\",l);$1=\"\";$2=\"\";print l\":\"k\"\\t\"substr($0,3)}", "/usr/share/X11/xkb/rules/evdev.lst"]
        stdout: StdioCollector { onStreamFinished: plan.boards = text.split("\n").filter(l => l && !l.startsWith("custom")).map(l => l.split("\t")).map(l => ({ value: l[0], name: l[1], note: "" })).sort((a, b) => a.name.localeCompare(b.name)) }
    }
    Process {
        running: true
        command: [...plan.helper, "zones"]
        stdout: StdioCollector { onStreamFinished: plan.zones = text.split("\n").filter(l => l).map(l => l.split("\t")).map(l => ({ value: l[0], name: l[0].split("/").pop().replace(/_/g, " "), land: l[1], note: l[1] + ", " + l[2], code: l[3] ?? "", lat: angle(l[4], 0), lon: angle(l[4], 1) })).sort((a, b) => a.name.localeCompare(b.name)) }
    }

    // ---- Disk
    property var disks: []
    property bool looked: false
    property bool away: false // opened in a GlOS that was not started from the stick: it can be looked at, not used
    property var disk: null // { disk, mark, name, size, free, holds }
    property string way: "" // free: next to what is there. again: in place of the GlOS that is there. whole: everything on the disk goes. Empty until somebody chooses, when something would have to be erased
    readonly property bool windows: disk?.holds === "windows"
    readonly property bool again: (disk?.glos ?? 0) > 0 // there is a GlOS already
    readonly property bool fits: (disk?.free ?? 0) > 0 // the largest free piece, when it is large enough
    // Read from the disk itself: 'windows' and 'fits' may still speak of the disk before when this runs.
    onDiskChanged: {
        const room = (disk?.free ?? 0) > 0 && !((disk?.glos ?? 0) > 0);
        if (disk && disk.mark === wayOf && way !== "" && (way !== "free" || room)) return;
        wayOf = disk?.mark ?? "";
        way = !disk ? "" : disk.holds === "nothing" ? "whole" : room ? "free" : "";
    }
    property string wayOf: ""
    function gb(size: real): string { return size >= 1e12 ? (size / 1e12).toFixed(1).replace(/\.0$/, "") + " TB" : Math.round(size / 1e9) + " GB" }
    readonly property string loss: !disk ? "" : way === "free" ? (windows ? "Windows and your files stay as they are." : "What is on this disk stays as it is.") : way === "again" ? "The GlOS that is there now will be erased, with its files." + (windows && disk.volumes ? " Windows and your other volumes stay as they are." : windows ? " Windows stays as it is." : disk.volumes ? " Your other volumes stay as they are." : "") : disk.holds === "windows" ? "Windows and everything else on this disk will be erased." : disk.holds === "other" ? "Everything on this disk will be erased." : "This disk is empty."
    function look(): void { list.running = true }
    Process {
        id: list
        running: true
        command: [...plan.helper, "disks"]
        onExited: code => plan.away = code === 3
        stdout: StdioCollector {
            onStreamFinished: {
                try { plan.disks = JSON.parse(text); } catch (e) { plan.disks = []; }
                const same = plan.disks.find(d => d.mark === plan.disk?.mark);
                plan.disk = same ?? (plan.disks.length === 1 ? plan.disks[0] : null);
                plan.looked = true;
            }
        }
    }

    // ---- The person
    property string person: ""
    property string host: "my-computer"
    property string password: ""
    property bool lock: false // the disk is locked, and asks for the password at every start
    readonly property int least: lock ? 8 : 4
    property string key: "" // the recovery key, shown once at the end
    property string hue: "" // of their picture, blue when empty
    property var taken: []
    Process { running: true; command: ["sh", "-c", "cut -d: -f1 /run/glos-live/system/etc/passwd /run/glos-live/system/etc/group"]; stdout: StdioCollector { onStreamFinished: plan.taken = text.split("\n") } }
    readonly property string login: {
        const plain = person.trim().toLowerCase().normalize("NFD").replace(/[^a-z0-9]/g, "").replace(/^\d+/, "").slice(0, 28) || "owner";
        return taken.includes(plain) ? plain + "1" : plain;
    }

    // ---- The stick is read once while the person answers, so a bad copy is found before anything is erased.
    property string stick: "" // empty while it reads, then whole or damaged
    property int read: 0
    Process {
        running: true
        command: [...plan.helper, "check"]
        stdout: SplitParser { onRead: line => { if (line.startsWith("at ")) plan.read = Number(line.slice(3)); else plan.stick = line; } }
        onExited: if (plan.stick === "") plan.stick = "damaged"
    }

    // ---- Carrying it out
    property int percent: 0
    property string doing: ""
    property var past: []
    property var notes: []
    property bool erased: false
    property string wrong: ""
    property double began: 0
    property double now: 0
    readonly property int minutes: percent < 6 ? 0 : Math.max(1, Math.ceil((now - began) / percent * (100 - percent) / 60000))
    Timer { running: plan.at === "run" && plan.wrong === ""; interval: 1000; repeat: true; onTriggered: plan.now = Date.now() }
    function install(): void {
        if (work.running) return;
        at = "run"; key = ""; percent = 0; doing = "disk"; past = []; notes = []; wrong = ""; erased = false;
        began = now = Date.now();
        work.stdinEnabled = true;
        work.running = true;
    }
    Process {
        id: work
        command: [...plan.helper, "go"]
        onStarted: {
            const all = { disk: plan.disk.disk, mark: plan.disk.mark, way: plan.way, login: plan.login, name: plan.person.trim(), host: plan.host, password: plan.password, lock: plan.lock ? "yes" : "no", zone: plan.zone, keyboard: plan.keyboard,
                glass: Look.glass, night: String(Settings.all.night ?? false), sun: String(Settings.all.followSun ?? false), face: plan.hue };
            write(Object.entries(all).map(([k, v]) => k + "\t" + v + "\n").join(""));
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => {
                const cut = line.indexOf(" "), word = cut < 0 ? line : line.slice(0, cut), rest = line.slice(cut + 1);
                if (word === "at") plan.percent = Math.max(plan.percent, Number(rest));
                else if (word === "doing") { if (plan.doing !== rest) plan.past = [...plan.past, plan.doing]; plan.doing = rest; }
                else if (word === "note") plan.notes = [...plan.notes, rest];
                else if (word === "key") plan.key = rest;
                else if (word === "erased") plan.erased = rest === "yes";
                else if (word === "done") { plan.password = ""; plan.at = "done"; }
            }
        }
        stderr: StdioCollector { id: said }
        onExited: code => { if (plan.at !== "done") plan.wrong = said.text.trim().split("\n").pop() || "It stopped while " + ({ disk: "preparing the disk", copy: "copying GlOS", you: "setting up your account", drivers: "adding the drivers", last: "finishing" }[plan.doing] ?? "working") + "."; }
    }
}
