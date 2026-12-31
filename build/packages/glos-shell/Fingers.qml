pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The fingerprint reader, if there is one, and the fingers it knows of the person who is signed in.
Singleton {
    id: fingers

    property string state: "" // "none", "unknown" when it has no driver, or "ready"
    property int touches: 0 // how many a new finger takes
    property var list: [] // "right-index-finger" ...
    readonly property var every: [].concat(...["right", "left"].map(s => ["index-finger", "thumb", "middle-finger", "ring-finger", "little-finger"].map(f => s + "-" + f)))
    readonly property var free: every.filter(f => !list.includes(f))
    function named(finger: string): string { const [side, ...rest] = finger.split("-"); return side[0].toUpperCase() + side.slice(1) + " " + rest.join(" ") }

    function look(): void { asks.running = true }
    // Written down for the sign-in screen at once, by the desktop and by Settings, whichever looked.
    onListChanged: if (state !== "") Quickshell.execDetached(["/usr/lib/glos/glos-people", "finger", String(list.length > 0)])
    Process {
        id: asks
        running: true
        command: ["/usr/lib/glos/glos-finger", "state"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [state, touches, ...list] = text.trim().split(/\s+/);
                fingers.state = state; fingers.touches = Number(touches) || 0; fingers.list = list;
            }
        }
    }
}
