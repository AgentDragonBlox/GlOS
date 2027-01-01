pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Going on without Enter: how many characters the person's own password has, noted whenever it was right or is changed. Only the
// number is kept (glos-people). A wrong password does not change it, so the next right one goes on by itself again.
Singleton {
    id: quick
    readonly property bool on: Settings.all.quickSignIn ?? true
    property int saved: 0
    readonly property int length: on ? saved : 0
    function look(): void { known.running = true } // the sign-in screen or Settings may know better meanwhile
    function learn(n: int): void {
        const now = on ? n : 0;
        if (now === saved) return;
        saved = now;
        Quickshell.execDetached(["/usr/lib/glos/glos-people", "mine", String(now)]);
    }
    onOnChanged: if (!on) learn(0)
    Process { id: known; running: true; command: ["/usr/lib/glos/glos-people", "known"]; stdout: StdioCollector { onStreamFinished: quick.saved = Number(text.trim()) || 0 } }
}
