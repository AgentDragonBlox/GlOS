pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// The keyboards somebody types on: one, or two to change between. By the names the system knows them by, such as "de" or "us:dvorak".
Singleton {
    id: boards
    property var all: [] // { value, name }
    readonly property string main: Settings.all.keyboard || "us"
    readonly property string second: Settings.all.keyboard2 || ""
    readonly property string now: second && Settings.all.keyboardNow === "second" ? second : main
    function called(value: string): string { return all.find(b => b.value === value)?.name ?? value }
    function mark(value: string): string { return value.split(":")[0].slice(0, 3).toUpperCase() } // for the taskbar
    function swap(): void { if (second) Settings.set("keyboardNow", now === main ? "second" : "") }
    Process {
        running: true
        command: ["awk", "/^! /{part=$2;next} part==\"layout\"&&NF{k=$1;$1=\"\";print k\"\\t\"substr($0,2)} part==\"variant\"&&NF{k=$1;l=$2;sub(/:$/,\"\",l);$1=\"\";$2=\"\";print l\":\"k\"\\t\"substr($0,3)}", "/usr/share/X11/xkb/rules/evdev.lst"]
        stdout: StdioCollector { onStreamFinished: boards.all = text.split("\n").filter(l => l && !l.startsWith("custom")).map(l => l.split("\t")).map(l => ({ value: l[0], name: l[1] })).sort((a, b) => a.name.localeCompare(b.name)) }
    }
}
