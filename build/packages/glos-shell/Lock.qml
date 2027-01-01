import GlOS
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland

// The lock screen. Hyprland itself keeps everything hidden while it is on, even if the desktop stops:
// then the desktop starts again, finds the mark, and locks at once.
Scope {
    id: lock
    readonly property string mark: Quickshell.env("XDG_RUNTIME_DIR") + "/glos-locked"
    property string word: ""
    property string wrong: ""
    property int long: 0 // how long the password is that is being tried
    property var from: null // where it was typed
    property int tries: 0
    property string hint: "" // what the fingerprint reader says
    property int missed: 0
    property bool open: false // there is no password

    function on(): void { if (!held.locked) { Settings.set("keyboardNow", ""); Quickshell.execDetached(["touch", mark]); look.running = true; Quick.look(); held.locked = true; missed = 0; hint = ""; Fingers.look(); feel.restart(); Desk.close(); } }
    function off(): void { held.locked = false; feel.stop(); hand.abort(); Quickshell.execDetached(["rm", "-f", mark]); word = ""; }

    Process { id: look; running: true; command: ["sh", "-c", "passwd -S; exec /usr/lib/glos/glos-people open"]; stdout: StdioCollector { onStreamFinished: lock.open = text.split(" ")[1] === "NP" } }
    Connections { target: Desk; function onLock() { lock.on() } }
    FileView { path: lock.mark; printErrors: false; onLoaded: lock.on() }

    WlSessionLock {
        id: held
        onSecureChanged: Desk.locked = secure
        WlSessionLockSurface {
            id: surface
            color: "black"
            Welcome {
                id: face
                anchors.fill: parent
                people: [{ login: Quickshell.env("USER"), name: Machine.person, face: Settings.all.face ? Machine.face : "", wall: Settings.all.wallpaper ? Settings.file(Settings.all.wallpaper) : "", glass: Look.glass, night: Look.night, keys: Settings.all.keyboard, open: lock.open, length: Quick.length }]
                music: true
                finger: hand.active && !steady.running
                hint: lock.hint
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: 220 } }
                onEntered: word => { lock.word = word; lock.long = word.length; lock.from = face; if (!pam.start()) refuse("The password could not be checked. Try again."); }
                onPower: what => Desk.power(what)
                Connections { target: lock; function onTriesChanged() { face.refuse(lock.wrong) } }
            }
        }
    }
    // A finger is asked for beside the password. After five that did not fit, only the password opens it.
    Timer { id: feel; interval: 400; onTriggered: if (held.locked && !Desk.asleep && !hand.active && lock.missed < 5 && Fingers.list.length > 0) hand.start() }
    // A wait that the computer sleeps through never ends well, so it ends before and starts afresh after.
    Connections { target: Desk; function onAsleepChanged() { if (!held.locked) return; if (Desk.asleep) { feel.stop(); hand.abort(); } else { feel.interval = 400; feel.restart(); } } }
    Timer { id: steady; interval: 900; running: hand.active } // a reader that gives up at once is not one to offer
    Connections { target: Fingers; function onListChanged() { if (held.locked) feel.restart() } }
    PamContext {
        id: hand
        config: "glos-finger"
        onPamMessage: {
            if (responseRequired) { abort(); return; }
            if (/failed to match/i.test(message)) { lock.missed++; Sounds.play("no"); lock.hint = lock.missed < 5 ? "That finger is not known. Try again" : "Type your password now"; if (lock.missed >= 5) abort(); }
            else if (/again/i.test(message)) lock.hint = "Touch it once more";
        }
        onCompleted: result => {
            if (result === PamResult.Success) { lock.hint = ""; lock.off(); return; }
            feel.interval = 1500; // the reader may have slept with the computer
            feel.restart();
        }
    }
    PamContext {
        id: pam
        config: "glos-lock"
        onPamMessage: {
            if (responseRequired) respond(lock.word);
            else if (/locked/i.test(message)) lock.wrong = "Too many tries. Wait a minute.";
        }
        onCompleted: result => {
            lock.word = "";
            if (result === PamResult.Success) { lock.wrong = ""; Quick.learn(lock.long); lock.off(); return; }
            if (!/^Too/.test(lock.wrong)) lock.wrong = result === PamResult.MaxTries ? "Too many tries. Wait a minute." : "That is not the right password";
            if (!(lock.from?.strays ?? false)) Sounds.play("no");
            lock.tries++;
            lock.wrong = "";
        }
    }
}
