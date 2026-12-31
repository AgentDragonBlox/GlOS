import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// A second copy of somebody's files on another drive.
SetPage {
    id: page
    title: "Backup"
    help: "A second copy of your files, on another drive."
    readonly property bool on: Backup.drive !== ""
    readonly property bool soon: on && Backup.last > 0
    property var drives: [] // { id, name, at, free, all, own }
    property var old: [] // { folder, name, made }
    property string wrong: ""

    function size(n: real): string { const gb = n / 1e9; return gb >= 1000 ? (gb / 1000).toFixed(1) + " TB" : gb >= 10 ? Math.round(gb) + " GB" : gb.toFixed(1) + " GB"; }
    Process {
        id: look
        running: true
        command: ["/usr/lib/glos/glos-backup", "drives"]
        stdout: StdioCollector { onStreamFinished: page.drives = text.split("\n").filter(l => l).map(l => l.split("\t")).map(l => ({ id: l[0], name: l[1], at: l[2], free: Number(l[3]), all: Number(l[4]), own: l[6] === "own" })) }
    }
    Process {
        id: find
        running: true
        command: ["/usr/lib/glos/glos-backup", "old"]
        stdout: StdioCollector { onStreamFinished: page.old = text.split("\n").filter(l => l).map(l => l.split("\t")).map(l => ({ folder: l[0], name: l[1], made: Number(l[2]) })) }
    }
    Timer { interval: 4000; repeat: true; running: page.visible && !work.running; onTriggered: { look.running = true; Backup.look(); } }
    Process {
        id: work
        stderr: StdioCollector { id: said }
        onExited: code => { page.wrong = code === 0 ? "" : said.text.trim().split("\n").pop(); Backup.look(); find.running = true; if (code === 0 && command[1] === "on") Backup.run(); }
    }
    function use(id: string): void { work.command = ["/usr/lib/glos/glos-backup", "on", id]; work.running = true; }

    Rectangle {
        width: parent.width; height: words.height + 34
        radius: 13
        color: Tone.card
        Image { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 60; height: 56; fillMode: Image.PreserveAspectFit; source: page.soon && !["full", "failed"].includes(Backup.state) ? "icons/set-done.png" : "icons/set-shield.png"; sourceSize: Qt.size(160, 150) }
        Column {
            id: words
            x: 90; anchors.verticalCenter: parent.verticalCenter
            width: side.x - x - 12
            spacing: 2
            PageText {
                width: parent.width; size: 16; strong: true
                text: Backup.state === "going" ? "Copying your files" : Backup.state === "back" ? "Bringing your files back" : Backup.state === "full" ? "The drive is full" : Backup.state === "failed" ? "The backup did not finish" : Backup.state === "returned" ? "Your files are back" : !page.on ? "No backup yet" : page.soon ? "Your files are safe" : "Waiting for the first copy"
            }
            PageText {
                width: parent.width; faint: true
                text: Backup.busy ? Backup.part + "%. You can keep working." : Backup.state === "full" ? "It needs " + Backup.words + " GB more. Make room, or choose a larger drive." : Backup.state === "failed" ? Backup.words : !page.on ? "Choose a drive below. A USB stick or an outside disk is best." : "Last copy: " + Backup.when(Backup.last) + (Backup.at ? "" : ". Plug in \u201c" + Backup.name + "\u201d for the next one.")
            }
            Tube { visible: Backup.busy; width: Math.min(360, parent.width); part: Backup.part / 100; moving: Backup.busy }
        }
        Row {
            id: side
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 8
            PageButton { visible: Backup.state === "going"; name: "Stop"; onUsed: Quickshell.execDetached(["/usr/lib/glos/glos-backup", "stop"]) }
            PageButton { visible: page.on && !Backup.busy && Backup.at !== ""; blue: true; name: "Back up now"; onUsed: Backup.run() }
        }
    }
    PageText { visible: page.wrong !== ""; x: 14; width: parent.width - 28; color: Tone.wrong; text: page.wrong }
    SetGroup {
        visible: page.on
        SetRow { name: "Look at the copies"; help: "Also what you changed or deleted in the last three months."; PageButton { name: "Open"; enabled: Backup.at !== ""; onUsed: Quickshell.execDetached(["glos-files", Backup.folder]) } }
        SetRow { visible: Backup.missed > 0 && !Backup.busy; name: Backup.missed === 1 ? "1 file was left out" : Backup.missed + " files were left out"; help: "Their names or kinds do not fit on this drive."; bad: true }
        SetRow { name: "When"; help: "Once a day, when the drive is there."; PageButton { name: "Turn off"; enabled: !Backup.busy; onUsed: { work.command = ["/usr/lib/glos/glos-backup", "off"]; work.running = true; } } }
    }
    SetGroup {
        title: page.on ? "Use another drive" : "Drives"
        visible: !Backup.busy
        SetRow { visible: page.drives.filter(d => d.id !== Backup.drive).length === 0; name: "Plug in a drive"; help: "It appears here." }
        Repeater {
            model: ScriptModel { values: page.drives.filter(d => d.id !== Backup.drive); objectProp: "id" }
            SetRow {
                id: drive
                required property var modelData
                name: modelData.name
                help: (modelData.free ? page.size(modelData.free) + " free of " : "") + page.size(modelData.all) + (modelData.own ? ". On this computer\u2019s own disk: if that breaks, the copy is gone too." : "")
                PageButton { name: "Use"; enabled: !work.running; onUsed: page.use(drive.modelData.id) }
            }
        }
    }
    SetGroup {
        title: "Bring files back"
        visible: !Backup.busy && (page.old.length > 0 || page.soon && Backup.at !== "")
        SetRow { visible: page.soon && Backup.at !== ""; name: "Everything from the last copy"; help: "Files that are here and newer stay."; PageButton { name: "Bring back"; onUsed: { work.command = ["/usr/lib/glos/glos-backup", "back", Backup.folder]; work.running = true; } } }
        Repeater {
            model: page.old
            SetRow { id: other; required property var modelData; name: "From another computer" + (modelData.name ? ", " + modelData.name : ""); help: Backup.when(modelData.made); PageButton { name: "Bring back"; onUsed: { work.command = ["/usr/lib/glos/glos-backup", "back", other.modelData.folder]; work.running = true; } } }
        }
    }
    PageText { x: 14; width: parent.width - 28; faint: true; text: "The copies are plain files. Whoever has the drive can open them." }
}
