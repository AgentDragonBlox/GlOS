pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Going on without Enter: how many characters the person's own password has, learnt when it was last right. Only the number is
// kept, in a file nobody else can read. The sign-in screen keeps its own (glos-people), as it cannot open anybody's home.
Singleton {
    id: quick
    readonly property bool on: Settings.all.quickSignIn ?? true
    property int saved: 0
    property int missed: 0
    readonly property int length: on ? saved : 0
    readonly property string path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/glos/length"
    function learn(n: int): void {
        missed = 0;
        const now = on ? n : 0;
        if (now === saved) return;
        saved = now;
        Quickshell.execDetached(["sh", "-c", 'umask 077; mkdir -p "${1%/*}" && echo "$2" >"$1"', "sh", path, String(now)]);
    }
    function miss(): void { if (++missed >= 2) learn(0) } // it was changed somewhere else, so it is learnt anew
    onOnChanged: if (!on) learn(0)
    FileView { path: quick.path; blockLoading: true; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: quick.saved = Number(text().trim()) || 0 }
}
