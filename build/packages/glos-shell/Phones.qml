pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// The phones that are linked with this computer, or could be. Only while the link is switched on.
Singleton {
    id: phones
    readonly property bool on: Settings.all.phone ?? false
    property var all: []
    signal came(path: string, from: string)
    onOnChanged: if (!on) all = []
    function act(what: string, phone: var, ...more): void { Quickshell.execDetached(["/usr/lib/glos/glos-phone", what, phone.id, ...more]) }
    Process {
        id: watch
        running: phones.on
        command: ["/usr/lib/glos/glos-phone", "watch"]
        stdout: SplitParser { onRead: line => { try { const got = JSON.parse(line); if (Array.isArray(got)) phones.all = got; else if (got.came) phones.came(got.came, got.from); } catch (e) {} } }
    }
}
