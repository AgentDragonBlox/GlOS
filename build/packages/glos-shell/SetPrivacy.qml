import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

SetPage {
    id: page
    title: "Privacy"
    help: "You decide what apps can use."
    property string disk: ""
    property var watching: []
    Process {
        running: true
        command: ["sh", "-c", 'lsblk -nso TYPE "$(findmnt -no SOURCE / | sed "s/\\[.*//")" 2>/dev/null | grep -q crypt && echo On || echo Off']
        stdout: StdioCollector { onStreamFinished: page.disk = text.trim() }
    }
    // Who holds a camera open right now.
    Process {
        id: camera
        running: true
        command: ["sh", "-c", 'ls /dev/video* >/dev/null 2>&1 || { echo none; exit; }; for p in /proc/[0-9]*; do ls -l "$p/fd" 2>/dev/null | grep -q "/dev/video" && cat "$p/comm"; done | sort -u; true']
        stdout: StdioCollector { onStreamFinished: page.watching = text.split("\n").filter(l => l && l !== "wireplumber" && l !== "pipewire") }
    }
    Timer { interval: 4000; repeat: true; running: page.visible; onTriggered: camera.running = true }
    readonly property string town: Settings.all.town ?? ""

    SetBanner { picture: "icons/set-shield.png"; head: "GlOS collects nothing"; text: "No tracking, no adverts, no reports about you." }
    SetGroup {
        title: "In use right now"
        SetRow { name: "Camera"; PageText { faint: true; text: page.watching.includes("none") ? "No camera here" : page.watching.length ? page.watching.join(", ") : "Nobody is using it" } }
        SetRow {
            name: "Microphone"
            help: Machine.ear === null ? "" : Machine.deaf ? "Off. No app can hear you." : Machine.listeners.length ? "Listening: " + [...new Set(Machine.listeners)].join(", ") : "Nobody is listening."
            PageText { visible: Machine.ear === null; faint: true; text: "No microphone here" }
            Flip { visible: Machine.ear !== null; name: "Microphone"; on: !Machine.deaf; onUsed: Machine.setDeaf(on) }
        }
    }
    SetGroup {
        SetRow {
            name: "Weather town"
            help: page.town && !Shelf.has("weather") && !(Settings.all.followSun ?? false) ? "The weather gadget is off, so nobody is asked about \u201c" + page.town + "\u201d." : page.town ? "The weather gadget asks open-meteo.com about \u201c" + page.town + "\u201d. Nothing else is sent." : "No town is set, so the weather gadget asks nobody."
            PageButton { visible: page.town !== ""; name: "Forget"; onUsed: Settings.set("town", "") }
        }
        SetRow { name: "Disk lock"; help: page.disk === "On" ? "Files stay unreadable without your password." : "Anyone who takes the disk out can read your files. This is chosen when GlOS is installed."; PageText { faint: true; text: page.disk } }
    }
}
