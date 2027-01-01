pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Looks for new versions without changing anything, and installs them when asked.
Singleton {
    id: updates
    property var ready: [] // names
    property string state: "" // "", "looking", "installing", "failed", "offline", "untrusted", "nowhere" (no address for updates yet) or "restart"
    property bool left: false // what is ready is the version somebody just went back from
    property double since: 0 // nothing newer has passed the tests since then, when that is long ago
    property string now: ""
    property real part: 0 // how much of it is done
    property var repairs: [] // what has a security hole that the update closes, the worst first
    property string level: "" // of the worst one: "critical", "important" or "some"
    property string day: "" // the update that is ready
    readonly property bool guarding: guard.said.startsWith("installing") // GlOS is installing it by itself
    property bool alone: true // it may
    signal found()
    signal guarded(bool restart) // it did

    // What a person calls it, for the few names that would say something to them.
    readonly property var known: ({ firefox: "Firefox", linux: "Linux", "linux-lts": "Linux", hyprland: "Hyprland", networkmanager: "NetworkManager", openssl: "OpenSSL", openssh: "OpenSSH" })
    function repaired(): string {
        const names = [...new Set(repairs.map(n => known[n] ?? (/^(glos-|hyprglass|quickshell)/.test(n) ? "GlOS" : n)))], more = names.length - 2;
        return more > 0 ? names.slice(0, 2).join(", ") + " and " + more + " more" : names.join(" and ");
    }

    function check(): void { if (!look.running && !work.running && !guarding) { state = "looking"; look.running = true; } }
    function install(): void { if (!work.running && !guarding) { state = "installing"; part = 0; now = "Waiting for your password"; work.running = true; } }

    FileView { id: start; path: "/proc/sys/kernel/random/boot_id"; blockLoading: true }
    Process {
        id: look
        // On a copy of the lists, so nothing on the computer changes: that would leave it half updated.
        command: ["/usr/lib/glos/glos-days", "look"]
        stdout: StdioCollector { id: names }
        onExited: code => {
            if (code !== 0) { if (code === 4) { updates.ready = []; Settings.set("updatesReady", 0); } updates.state = code === 4 ? "nowhere" : code === 5 ? "untrusted" : "offline"; return; }
            const lines = names.text.split("\n").filter(n => n);
            updates.ready = lines.filter(n => n[0] !== "#");
            updates.since = 1000 * Number((lines.find(n => n.startsWith("#since ")) ?? "").slice(7));
            updates.left = lines.includes("#left");
            updates.day = (lines.find(n => n.startsWith("#day ")) ?? "").slice(5);
            const holes = lines.filter(n => n.startsWith("#repairs ")).map(n => n.split(" "));
            updates.level = holes[0]?.[1] ?? "";
            updates.repairs = holes.filter(h => h[1] === updates.level).map(h => h[2]);
            updates.state = "";
            Settings.set("checkedAt", Date.now());
            Settings.set("checkedStart", start.text().trim());
            Settings.set("updatesReady", updates.ready.length);
            if (updates.ready.length && !updates.left) updates.found();
        }
    }
    Process {
        id: work
        command: ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "update"]
        stdout: SplitParser {
            onRead: line => {
                if (/^:: Synchron/.test(line)) updates.now = "Looking for the newest versions";
                else if (/^:: Retrieving|downloading/.test(line)) updates.now = "Downloading";
                else {
                    const [, said] = /^(?:\(\s*\d+\/\d+\)\s*)?(.*)$/.exec(line), one = /^(?:installing|upgrading|reinstalling|downgrading) ([^\s.\[#]+)/.exec(said);
                    if (one) updates.now = "Installing " + one[1];
                    else if (/^(Keeping a copy|Bringing the start-up)/.test(said)) updates.now = said.replace(/\.+$/, "");
                    else if (said !== line) updates.now = /^[a-z]/.test(said) ? "Checking what was downloaded" : "Finishing";
                }
            }
        }
        onExited: code => {
            if (code === 126 || code === 127) { updates.state = ""; return; } // the person closed the password question
            updates.ended(code);
        }
    }
    function ended(code: int): void {
        if (code !== 0 && code !== 10) { state = code === 3 ? "offline" : code === 5 ? "untrusted" : "failed"; return; }
        clean();
        state = code === 10 ? "restart" : "";
    }
    // How far along it is, written by glos-days: a number up to 100, then "end" and how it went. Settings may have been
    // closed and opened again meanwhile, so whoever finds a number here joins in.
    property bool joined: false
    FileView {
        id: far
        path: "/run/glos/far"; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const [what, code] = text().trim().split(" ");
            if (what === "end") {
                if (updates.joined) { updates.joined = false; if (!updates.guarding) updates.ended(Number(code)); }
                return;
            }
            if (!(Number(what) > 0)) return;
            if (!work.running && !updates.guarding && updates.state !== "installing") { updates.joined = true; updates.part = 0; updates.now = "An update"; updates.state = "installing"; }
            updates.part = Math.max(updates.part, Number(what) / 100);
        }
    }
    function clean(): void { ready = []; repairs = []; level = ""; Settings.set("updatesReady", 0); Settings.set("checkedAt", Date.now()); }

    // ---- Security updates that GlOS installs by itself (glos-days guard).
    FileView {
        id: guard
        property string said: ""
        path: "/run/glos/guard"; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoadFailed: said = ""
        onLoaded: {
            const before = said, what = text().trim().split(" ");
            said = text().trim();
            if (said === before) return;
            if (what[0] === "installing") { updates.part = 0; updates.state = "installing"; updates.now = "A security update"; }
            else if (what[0] === "restart" || what[0] === "done") { updates.clean(); updates.state = what[0] === "restart" ? "restart" : ""; updates.guarded(what[0] === "restart"); }
            else if (what[0] === "waiting") { if (updates.state === "installing") updates.state = ""; if (what[2] !== updates.day) updates.check(); }
        }
    }
    FileView {
        id: may
        path: "/etc/glos/alone"; printErrors: false
        onLoaded: updates.alone = text().trim() !== "no"
    }
    function leave(yes: bool): void { if (!ask.running) { ask.command = ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "alone", yes ? "yes" : "no"]; ask.running = true; } }
    Process { id: ask; onExited: may.reload() }
}
