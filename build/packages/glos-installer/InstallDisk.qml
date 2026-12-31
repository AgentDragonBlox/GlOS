import QtQuick
import GlOS

InstallPage {
    id: page
    readonly property real room: (Plan.way === "again" ? Plan.disk?.glos : Plan.disk?.free) ?? 0
    readonly property real mine: Plan.disk ? room / Plan.disk.size : 0
    title: "Where should GlOS go?"
    sub: Plan.away ? "GlOS can only be installed when the computer was started from the GlOS USB stick." : !Plan.looked ? "Looking at the disks\u2026" : Plan.disks.length === 0 ? "No disk was found that GlOS could go on." : !Plan.disk ? "This computer has more than one disk. Pick the one for GlOS." : Plan.disk.holds === "windows" ? Plan.again ? "Windows and GlOS are on this disk. Choose what happens." : "Windows is on this disk. " + (Plan.fits ? "You can keep it." : "To keep it, make room for GlOS in Windows first.") : "Pick what happens to the disk."
    Component.onCompleted: Plan.look()

    Row {
        id: ways
        width: parent.width
        spacing: 10
        Repeater {
            model: [
                Plan.again ? { way: "again", name: "Replace GlOS", help: "Erases only the GlOS that is there, with its files.", on: true } :
                    { way: "free", name: Plan.disk && !Plan.windows && Plan.disk.holds === "other" ? "Use the free space" : "Next to Windows", help: Plan.away ? "Start from the USB stick first." : !Plan.disk ? "Pick a disk first." : Plan.fits ? "Keeps what is there. You choose which one to start." : Plan.windows ? "Needs 30 GB that no part uses." : "Windows is not on this disk.", on: Plan.fits && Plan.disk?.holds !== "nothing" },
                { way: "whole", name: "Use the whole disk", help: Plan.away ? "Start from the USB stick first." : !Plan.disk ? "Pick a disk first." : Plan.windows ? "Erases Windows and everything else on it." : "Erases everything that is on it now.", on: Plan.disk !== null },
                { way: "", name: "Divide it by hand", help: "Not in this version yet.", on: false }
            ]
            Press {
                id: way
                required property var modelData
                readonly property bool picked: modelData.on && Plan.way === modelData.way
                width: (ways.width - 20) / 3; height: 82
                name: modelData.name
                enabled: modelData.on
                opacity: modelData.on ? 1 : 0.55
                onUsed: Plan.way = modelData.way
                Rectangle { anchors.fill: parent; radius: 14; color: way.picked ? Plan.picked : Plan.card; border { width: way.picked ? 2.5 : way.activeFocus ? 2 : 0; color: way.picked ? "#2f9fe8" : "#4aa8ee" } }
                PageText { x: 15; y: 13; width: parent.width - 30; size: 15; strong: true; text: way.modelData.name }
                PageText { x: 15; y: 35; width: parent.width - 30; text: way.modelData.help }
            }
        }
    }
    Column {
        y: 112
        width: parent.width
        visible: Plan.disks.length > 0
        spacing: 12
        Choice {
            visible: Plan.disks.length > 1
            name: "Disk"
            options: Plan.disks.map(d => ({ value: d.mark, name: (d.name || d.disk).slice(0, 20).trim() + ", " + Plan.gb(d.size) + (d.holds === "windows" ? ", Windows" : "") }))
            value: Plan.disk?.mark
            onPicked: value => Plan.disk = Plan.disks.find(d => d.mark === value)
        }
        Column {
            visible: Plan.disk !== null && Plan.way !== ""
            width: parent.width
            spacing: 11
            Item {
                width: parent.width; height: 20
                PageText { size: 14; strong: true; text: "This computer\u2019s disk" }
                PageText { anchors.right: parent.right; size: 14; strong: true; text: Plan.disk ? Plan.gb(Plan.disk.size) : "" }
            }
            // A thin share would not be seen, so neither end gets smaller than its words need.
            InstallTube { width: parent.width; height: 30; part: 1; first: Plan.way === "free" || page.mine < 0.98 && Plan.way === "again" ? Math.max(0.12, Math.min(0.88, 1 - page.mine)) : 0 }
            Item {
                visible: Plan.way === "free" || Plan.way === "again"
                width: parent.width; height: 40
                PageText { visible: page.mine < 0.98; size: 15; strong: true; text: (Plan.way === "again" && Plan.disk?.volumes ? (Plan.windows ? "Windows and your volumes, " : "Your volumes, ") : Plan.windows ? "Windows, " : "What is there now, ") + (Plan.disk ? Plan.gb(Plan.disk.size - page.room) : "") }
                PageText { visible: page.mine < 0.98; y: 21; text: Plan.way === "again" && Plan.disk?.volumes ? "They stay as they are, with all files" : "Stays as it is, with all its files" }
                PageText { anchors.right: parent.right; size: 15; strong: true; text: "GlOS, " + Plan.gb(page.room) }
                PageText { y: 21; anchors.right: parent.right; text: Plan.way === "again" ? "The old GlOS is erased" : "Free now" }
            }
            Item {
                visible: Plan.way === "whole"
                width: parent.width; height: 40
                PageText { size: 15; strong: true; text: "GlOS, all of it" }
                PageText { y: 21; text: Plan.disk?.name ?? "" }
            }
            Rectangle {
                visible: (Plan.way === "whole" || Plan.way === "again") && Plan.disk?.holds !== "nothing"
                width: parent.width; height: warn.height + 24; radius: 14
                color: Tone.night ? "#4a3410" : "#ffeccb"
                PageText { id: warn; x: 16; y: 12; width: parent.width - 32; size: 14; color: Tone.night ? "#ffe2ad" : "#5e3a00"; text: Plan.loss + " Copy anything you want to keep to another disk first." }
            }
        }
    }
    Column {
        y: Plan.disks.length > 1 ? 164 : 112
        width: parent.width
        spacing: 12
        visible: Plan.windows && !Plan.again && Plan.way === ""
        PageText { width: parent.width; size: 14; text: "To keep Windows, start it and right-click the Start button. Open Disk Management, right-click the C: drive, choose Shrink Volume, and type 102400 for 100 GB. Leave the new space empty. Then start from this USB stick again." }
        PageButton { name: "Look again"; onUsed: Plan.look() }
    }
    Column {
        y: 112
        width: parent.width
        spacing: 12
        visible: Plan.looked && Plan.disks.length === 0 && !Plan.away
        PageText { width: parent.width; size: 14; text: "GlOS needs a disk inside the computer with at least 30 GB. If there is one, open the computer\u2019s own settings (F2 as it starts, on a Dell), find SATA or storage operation, change RAID to AHCI, and start from the USB stick again. Do not change it if you want to keep Windows: Windows would stop starting." }
        PageButton { name: "Look again"; onUsed: Plan.look() }
    }
}
