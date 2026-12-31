pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// A laptop that is also a tablet: whether it is folded back, which side is up, and when the keyboard on the screen comes.
Singleton {
    id: fold

    property bool folded: false
    property bool touch: false // it has a touchscreen
    property bool tells: false // and a switch that says when it is folded
    property bool senses: false // and it feels which side is up
    property string side: "normal"
    property string turn: Settings.all.turn ?? "auto" // or "0" to "3", quarters by hand. The sign-in screen always turns by itself.
    property string keys: Settings.all.screenKeys ?? "folded" // or "always" or "never"

    readonly property bool handy: keys !== "never" && (folded || (keys === "always" && touch)) // there is a button for the keyboard
    readonly property bool turning: turn === "auto" && touch
    // Unfolded too: many never say that they are folded, and on its feet the sensor says "normal" anyway.
    readonly property int way: turn !== "auto" ? Number(turn) || 0 : !turning ? 0 : Math.max(0, ["normal", "left-up", "bottom-up", "right-up"].indexOf(side))
    onWayChanged: settle.restart()
    Timer { id: settle; interval: 350; onTriggered: Quickshell.execDetached(["hyprctl", "eval", `glos_turn(${fold.way})`]) } // not at every wobble
    Component.onCompleted: if (way !== 0) settle.start()

    // On a touchscreen the keyboard is as wide as the screen, and its keys are taller, but it never takes more than this height.
    function grow(across: real, height: real): real { return touch ? Math.max(1, Math.min((across - 24) / 872, (height - 24) / 237, 2.4)) : 1 }
    function wide(across: real, grown: real): real { return Math.min(across - 24, touch ? 872 * grown * 1.35 : 872) }

    FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/glos-fold"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const [, folded, touch, tells] = text().trim().split(" ");
            fold.touch = touch === "1"; fold.tells = tells === "1"; fold.folded = folded === "1";
        }
    }
    Process {
        running: fold.touch
        command: ["stdbuf", "-oL", "monitor-sensor", "--accel"]
        stdout: SplitParser {
            onRead: line => {
                const now = /orientation(?: changed)?:\s*([a-z-]+)/.exec(line);
                if (/Has accelerometer/i.test(line)) fold.senses = true;
                if (now && now[1] !== "undefined") fold.side = now[1]; // lying flat it keeps the side it had
            }
        }
    }
}
