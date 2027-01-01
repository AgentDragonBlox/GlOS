//@ pragma UseQApplication
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import Quickshell.Wayland

// Signing in, before anybody has a desktop. Runs as a user of its own that can open nothing.
ShellRoot {
    id: root
    property var people: []
    property int who: 0
    property string word: ""
    property string wrong: ""
    property bool ending: false
    property bool told: false // the person knows already why it did not work
    signal refused(string why)
    settings.watchFiles: false

    function keys(): void { // everyone types on their own keyboard
        const [layout, variant] = (people[who]?.keys || "us").split(":");
        Quickshell.execDetached(["hyprctl", "eval", `hl.config({ input = { kb_layout = "${layout.replace(/\W/g, "")}", kb_variant = "${(variant ?? "").replace(/[^\w-]/g, "")}" } })`]);
    }
    onWhoChanged: { keys(); missed = 0; hint = ""; stop(); feel.restart(); }

    // ---- A finger is asked for while nobody types. greetd does one thing at a time, so a password ends that first.
    property bool feeling: false
    property bool ends: false // it was told to end
    property string turn: "" // tells one wait from the next, for glos-finger
    property int missed: 0
    property string hint: ""
    function stop(): void { feel.stop(); if (feeling && !ends) { ends = true; Quickshell.execDetached(["touch", Quickshell.env("XDG_RUNTIME_DIR") + "/glos-finger-" + turn]); } }
    function ended(again: bool): void { feeling = ends = false; settles.restart(); if (asked) ask.start(); else if (again) feel.restart(); }
    Timer {
        id: feel
        interval: 900
        onTriggered: if (root.people[root.who]?.finger && !root.asleep && !root.feeling && !root.asked && !root.ending && root.missed < 5) { root.turn = String(Date.now()); root.feeling = true; Greetd.createSession(root.people[root.who].login); }
    }
    Timer { id: steady; interval: 900; running: root.feeling } // a reader that gives up at once is not one to offer
    // A wait that the computer sleeps through never ends well, so it ends before and starts afresh after.
    property bool asleep: false
    Process {
        running: true
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"]
        stdout: SplitParser { onRead: line => { const to = /PrepareForSleep \((true|false)/.exec(line); if (to) { root.asleep = to[1] === "true"; if (root.asleep) root.stop(); else if (!root.asked) feel.restart(); } } }
    }
    property string asked: "" // who gave a password
    Timer { id: settles; interval: 100 } // greetd grumbles once more after a wait that ended
    Timer { id: ask; interval: 120; onTriggered: Greetd.createSession(root.asked) }

    Process {
        running: true
        command: ["/usr/lib/glos/glos-people", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.people = text.split("\n").filter(l => l).map(l => {
                    const [login, name, glass, night, keys, face, wall, finger, open, length] = l.split("\t");
                    return { login, name, glass: glass || "clear", night: night === "true", keys, finger: finger === "true", open: open === "true", length: Number(length) || 0, face: Settings.file(face ?? ""), wall: Settings.file(wall ?? "") };
                });
                root.keys();
                feel.restart();
            }
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: panel
            required property var modelData
            screen: modelData
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "glos-sign-in"
            WlrLayershell.keyboardFocus: modelData === Quickshell.screens[0] ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
            Welcome {
                id: face
                anchors.fill: parent
                people: root.people
                who: root.who
                finger: root.feeling && !root.ends && !steady.running
                hint: root.hint
                opacity: root.people.length && !root.ending ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 260 } }
                onChosen: index => root.who = index
                onEntered: word => { root.word = word; root.wrong = ""; root.told = false; root.asked = person.login; root.stop(); if (!root.feeling) Greetd.createSession(person.login); }
                // Turned off before anybody signed in: the start went well, so the next one need not offer the earlier versions.
                onPower: what => Quickshell.execDetached(["sh", "-c", `[ ${what} = sleep ] || [ -s /run/glos-up/tried ] || { echo up >/run/glos-up/desktop && sleep 1; }; systemctl ${({ off: "poweroff", restart: "reboot", sleep: "suspend" })[what]}`])
                Connections { target: root; function onRefused(why) { face.refuse(why) } }
            }
        }
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) Greetd.respond(root.feeling ? "\u0001finger" + root.turn : root.word);
            else if (root.feeling) {
                if (/failed to match/i.test(message)) { root.missed++; root.hint = root.missed < 5 ? "That finger is not known. Try again" : "Type your password now"; if (root.missed >= 5) root.stop(); }
                else if (/again/i.test(message)) root.hint = "Touch it once more";
            }
            else if (/locked/i.test(message)) root.wrong = "Too many tries. Wait a minute.";
        }
        function onAuthFailure(message) { if (root.feeling) { root.ended(true); return; } root.asked = ""; root.word = ""; feel.restart(); root.refused(root.wrong || "That is not the right password"); root.told = true; }
        function onError(error) {
            console.warn("greetd:", error);
            if (settles.running) return;
            if (root.feeling) { root.ended(root.ends); return; } // the reader is gone: the password is still there
            root.asked = "";
            root.word = "";
            feel.restart();
            if (!root.told) root.refused(root.wrong || (/AUTH_ERR|authentication/i.test(error) ? "That is not the right password" : "It did not work. Try again."));
        }
        function onReadyToLaunch() {
            if (root.asked) Quickshell.execDetached(["/usr/lib/glos/glos-people", "length", root.asked, String(root.word.length)]);
            root.word = "";
            Quickshell.execDetached(["/usr/lib/glos/glos-people", "last", root.people[root.who].login]);
            root.ending = true;
            leave.start();
        }
        function onLaunched() { Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.exit()"]) }
    }
    Timer { id: leave; interval: 280; onTriggered: Greetd.launch(["/usr/lib/glos/glos-session"], [], false) }
}
