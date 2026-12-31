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
    signal found(int count)

    function check(): void { if (!look.running && !work.running) { state = "looking"; look.running = true; } }
    function install(): void { if (!work.running) { state = "installing"; now = "Waiting for your password"; work.running = true; } }

    Process {
        id: look
        // On a copy of the lists, so nothing on the computer changes: that would leave it half updated.
        command: ["/usr/lib/glos/glos-days", "look"]
        stdout: StdioCollector { id: names }
        onExited: code => {
            if (code !== 0) { if (code === 4) { updates.ready = []; Settings.set("updatesReady", 0); } updates.state = code === 4 ? "nowhere" : code === 5 ? "untrusted" : "offline"; return; }
            const before = updates.ready.length, lines = names.text.split("\n").filter(n => n);
            updates.ready = lines.filter(n => n[0] !== "#");
            updates.since = 1000 * Number((lines.find(n => n.startsWith("#since ")) ?? "").slice(7));
            updates.left = lines.includes("#left");
            updates.state = "";
            Settings.set("checkedAt", Date.now());
            Settings.set("updatesReady", updates.ready.length);
            if (updates.ready.length && !before && !updates.left) updates.found(updates.ready.length);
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
            if (code !== 0 && code !== 10) { updates.state = code === 3 ? "offline" : code === 5 ? "untrusted" : "failed"; return; }
            updates.ready = [];
            Settings.set("updatesReady", 0);
            Settings.set("checkedAt", Date.now());
            updates.state = code === 10 ? "restart" : "";
        }
    }
}
