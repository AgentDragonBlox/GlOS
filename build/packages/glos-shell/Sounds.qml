pragma Singleton
import GlOS
import QtQuick
import Quickshell

// GlOS's own sounds. glos-sound plays them, and leaves out what is switched off in Settings.
Singleton {
    id: sounds
    readonly property var off: Settings.all.soundsOff ?? []
    readonly property bool on: Settings.all.sounds ?? true
    property real busy: Quickshell.env("GLOS_FRESH") === "yes" ? Date.now() + 6500 : 0 // until when messages keep quiet: the sound for signing in is not talked over, and ten messages at once ring once

    function play(name: string): void { Quickshell.execDetached(["/usr/lib/glos/glos-sound", name]) }
    function hear(name: string): void { Quickshell.execDetached(["/usr/lib/glos/glos-sound", name, "hear"]) }
    function welcome(): void { busy = Date.now() + 4500; play("sign-in") }
    function ring(name: string): void {
        if (Date.now() < busy) return;
        busy = Date.now() + 1200;
        play(name);
    }
    // The computer goes off, or the person signs out: the sound first, which takes two seconds, or nobody would hear it.
    property bool leaving: false
    Timer { id: stayed; interval: 8000; onTriggered: sounds.leaving = false }
    function leave(how: var): void {
        if (leaving) return;
        leaving = true;
        stayed.restart();
        const heard = on && !off.includes("leave") && Machine.speaker !== null && !Machine.silent;
        Quickshell.execDetached(heard ? ["sh", "-c", "timeout 2 /usr/lib/glos/glos-sound leave; exec \"$@\"", "leave", ...how] : how);
    }
}
