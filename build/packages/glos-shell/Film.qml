pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// A recording of the screen: glos-film makes it. Its time runs in the right bar, and a click there ends it.
Singleton {
    id: film
    property var spot: null // what is recorded: { x, y, width, height, screen, whole }
    readonly property bool on: hand.running
    readonly property bool sound: Settings.all.filmSound ?? true // what the computer plays
    readonly property bool voice: Settings.all.filmVoice ?? false // the microphone
    property int seconds: 0
    readonly property string time: `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`
    property string file

    function start(part: rect, screen: var, whole: bool, round: real): void {
        if (on) return;
        spot = { x: part.x, y: part.y, width: part.width, height: part.height, screen: screen, whole: whole, round: round };
        seconds = 0; file = "";
        const n = v => String(Math.round(v));
        hand.command = ["/usr/lib/glos/glos-film", n(screen.x + part.x), n(screen.y + part.y), n(part.width), n(part.height), sound ? "1" : "0", voice ? "1" : "0"];
        soon.restart();
    }
    function stop(): void { if (on) hand.signal(15) }
    Timer { id: soon; interval: 260; onTriggered: hand.running = true } // the frost has gone by then
    Timer { interval: 1000; repeat: true; running: film.on && film.file !== ""; onTriggered: film.seconds++ }
    Process {
        id: hand
        stdout: SplitParser {
            onRead: line => {
                const at = line.indexOf(" "), [word, rest] = [line.slice(0, at), line.slice(at + 1)];
                if (word === "file") { film.file = rest; return; }
                film.spot = null;
                if (word === "failed") { Notices.tell("Nothing was recorded", rest, "", "film"); return; }
                const open = where => Apps.openPath(where, where.endsWith("Recordings"));
                Notices.add({ title: "Recording", text: (word === "full" ? "It ended because the disk is nearly full. " : "") + "Saved in Videos", glyph: "film", own: true, urgent: false, stay: 7000, go: () => open(rest),
                    actions: [{ text: "Play", invoke: () => open(rest) }, { text: "Show in folder", invoke: () => open(rest.slice(0, rest.lastIndexOf("/"))) }, { text: "Delete", invoke: () => Apps.throwAway(rest, "Recording") }] });
            }
        }
        onExited: film.spot = null
    }
}
