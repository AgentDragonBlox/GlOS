pragma Singleton
import GlOS
import Qt.labs.folderlistmodel
import QtQuick
import Quickshell
import Quickshell.Io

// Looking for viruses: in Downloads when something arrives there, on USB sticks, and where the person asks. glos-virus does
// the work, one thing after another, and is gone when it is done. Here is when it runs, and what is said about it.
Singleton {
    id: virus

    readonly property bool on: Settings.all.virus ?? true
    readonly property bool busy: work.running
    readonly property string doing: work.running ? now?.what ?? "" : "" // "new", "stick", "look" or "home"
    property real share: 0 // how far it is
    property var kept: [] // what was put away: { id, name, virus, from, at }
    property real lists: 0 // when they were fetched
    property var told: ({}) // the messages about them: each goes with what it is about
    property var last: null // what came of the last one that was asked for: { n, bad, why }

    property var now: null
    property var queue: []
    function start(what: string, files: var, name: string): void {
        if ((what === "new" || what === "stick") && !on) return;
        const job = { what: what, files: files, name: name, bad: [] };
        if (now && now.what === what && what === "new") { again = true; return; } // it looks once more at the end
        if (queue.some(j => j.what === what && String(j.files) === String(files))) return;
        queue = [...queue, job];
        next();
    }
    property bool again: false
    function next(): void {
        if (work.running || !queue.length) return;
        now = queue[0]; queue = queue.slice(1); share = 0;
        if (now.what === "look") Notices.add(now.note = { title: "Checking " + now.name, text: "", icon: "", glyph: "lock", actions: [], urgent: false, own: true, passing: true, sound: "", stay: 60000 });
        if (now.what === "home") last = null;
        work.command = ["/usr/lib/glos/glos-virus", now.what, ...now.files];
        work.running = true;
    }
    function stop(): void { queue = queue.filter(j => j.what !== "home"); if (now?.what === "home") work.running = false; }
    function look(files: var): void { if (files.length) start("look", files, files.length > 1 ? files.length + " items" : "\u201c" + files[0].split("/").pop() + "\u201d") }

    Process {
        id: work
        stdout: SplitParser {
            onRead: line => {
                let m; try { m = JSON.parse(line) } catch (e) { return }
                if (m.t === "at") virus.share = m.at / Math.max(1, m.of);
                else if (m.t === "bad") virus.now.bad.push(m);
                else if (m.t === "end") virus.now.end = m;
            }
        }
        onExited: {
            const job = virus.now;
            virus.now = null;
            virus.tell(job);
            if (virus.again) { virus.again = false; virus.start("new", [], ""); }
            virus.next();
            virus.refresh();
        }
    }
    function tell(job: var): void {
        if (job.note) Notices.drop(job.note);
        const end = job.end, page = () => Quickshell.execDetached(["glos-settings", "Privacy"]);
        if (job.what === "home") last = end ?? null;
        for (const b of job.bad.slice(0, 3)) {
            const note = { title: "Virus found", text: b.id ? "\u201c" + b.name + "\u201d holds a virus. GlOS has put it away, so it can do no harm." : "\u201c" + b.name + "\u201d holds a virus and could not be put away. Do not open it.",
                icon: "", glyph: "lock", urgent: true, own: true, stay: 30000, go: page, actions: [] };
            if (b.id) note.actions = [{ text: "Delete", invoke: () => virus.drop(b.id) }, { text: "Show", invoke: page }];
            Notices.add(note);
            if (b.id) told[b.id] = note;
        }
        if (job.bad.length > 3) Notices.add({ title: "Virus found", text: "There are " + (job.bad.length - 3) + " more. See them in Settings.", icon: "", glyph: "lock", urgent: true, own: true, stay: 30000, go: page, actions: [{ text: "Show", invoke: page }] });
        if (job.what === "home" && !end) return; // it was stopped
        if ((job.what === "look" || job.what === "home") && !job.bad.length)
            Notices.add({ title: !end || end.why ? "Not checked" : "No virus found", text: end?.why === "lists" ? "The lists of known viruses are not here yet. They come with the internet." : !end || end.why ? "It could not be looked at." : "In " + (job.what === "home" ? "your files" : job.name) + ".",
                icon: "", glyph: "lock", urgent: false, own: true, passing: true, sound: "", stay: 6000, actions: [] });
    }
    // Settings is a program of its own, and asks by way of this.
    IpcHandler {
        target: "virus"
        function look(files: string): void { try { virus.look(JSON.parse(files).files ?? []) } catch (e) {} }
        function home(): void { virus.start("home", [], "") }
        function stop(): void { virus.stop() }
        function state(): string { return JSON.stringify({ doing: virus.doing, waits: virus.queue.some(j => j.what === "home"), share: virus.share, last: virus.last }) }
    }

    // ---- What arrives in Downloads
    property bool watching: false // only the desktop does, not Settings
    onOnChanged: if (on && watching) came.restart()
    function watch(): void { watching = true; where.running = true }
    Process {
        id: where
        command: ["xdg-user-dir", "DOWNLOAD"]
        stdout: StdioCollector { onStreamFinished: { const at = text.trim(); folder.folder = "file://" + (at && at !== Quickshell.env("HOME") ? at : Quickshell.env("HOME") + "/Downloads"); first.at = true; first.start(); } }
    }
    property bool known: false // what is there already has been read
    FolderListModel { // it reads the folder anew whenever something changes there, and tells of new files before it is ready again
        id: folder; showDirs: true; showHidden: false
        onStatusChanged: { if (status !== FolderListModel.Ready || !virus.watching || !first.at) return; if (virus.known) came.restart(); else virus.known = true; }
    }
    Timer { id: came; interval: 1500; onTriggered: virus.start("new", [], "") }
    Timer { id: first; property bool at: false; interval: 60000; onTriggered: virus.start("new", [], "") } // what came while nobody was signed in

    function drop(id: string): void { Quickshell.execDetached(["/usr/lib/glos/glos-virus", "drop", id]); kept = kept.filter(k => k.id !== id); later.restart(); }
    function back(id: string): void { Quickshell.execDetached(["/usr/lib/glos/glos-virus", "back", id]); kept = kept.filter(k => k.id !== id); later.restart(); }
    function refresh(): void { tally.running = true; age.running = true; }
    Timer { id: later; interval: 800; onTriggered: virus.refresh() }
    Process { id: tally; command: ["/usr/lib/glos/glos-virus", "kept"]; stdout: StdioCollector { onStreamFinished: { try { virus.kept = JSON.parse(text) } catch (e) { return } for (const id in virus.told) if (!virus.kept.some(k => k.id === id)) { Notices.drop(virus.told[id]); delete virus.told[id]; } } } }
    Process { id: age; command: ["/usr/lib/glos/glos-virus", "lists"]; stdout: StdioCollector { onStreamFinished: virus.lists = Number(text) || 0 } }
}
