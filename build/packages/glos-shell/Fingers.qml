pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The fingerprint reader, if there is one, and the fingers it knows of the person who is signed in.
Singleton {
    id: fingers

    property string state: "" // "none", "unknown" when it has no driver, or "ready"
    property int touches: 0 // how many a new finger takes
    property var list: [] // "right-index-finger" ... The reader wants a name for each, but nobody is asked which finger it is
    readonly property var every: [].concat(...["index-finger", "thumb", "middle-finger", "ring-finger", "little-finger"].map(f => ["right-" + f, "left-" + f]))
    readonly property var free: every.filter(f => !list.includes(f))
    function named(finger: string): string { return "Fingerprint " + (every.indexOf(finger) + 1) } // it keeps its number when another one goes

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
                fingers.state = state; fingers.touches = Number(touches) || 0; fingers.list = every.filter(f => list.includes(f));
            }
        }
    }
}
