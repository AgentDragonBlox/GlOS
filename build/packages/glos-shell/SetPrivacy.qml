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
    property string key: "" // a new recovery key, for as long as this page is open
    property string wrong: ""
    Process {
        id: renew
        command: ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "recovery"]
        stdout: StdioCollector { id: said }
        onExited: code => { if (code === 0) page.key = said.text.trim(); page.wrong = code === 0 || code === 126 || code === 127 ? "" : "No new key could be made. The old one still works."; }
    }
    Process {
        running: true
        command: ["/usr/lib/glos/glos-lock", "on"]
        onExited: code => page.disk = code === 0 ? "On" : "Off"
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
        title: "Firewall"
        SetRow { name: "Firewall"; bad: Wall.wrong !== "" || !Wall.on; help: Wall.wrong || (Wall.on ? "Others on your network cannot reach this computer." : "Anyone on your network can try to reach this computer."); Flip { name: "Firewall"; on: Wall.on; enabled: !Wall.busy; onUsed: Wall.change(on ? "off" : "on") } }
        Repeater {
            model: Wall.on ? Wall.open : []
            SetRow { id: door; required property var modelData; name: modelData.name; help: "Others may reach it."; PageButton { name: "Close"; enabled: !Wall.busy; onUsed: Wall.change("close", door.modelData.port) } }
        }
    }
    SetGroup {
        SetRow {
            name: "Weather town"
            help: page.town && !Shelf.has("weather") && !(Settings.all.followSun ?? false) ? "The weather gadget is off, so nobody is asked about \u201c" + page.town + "\u201d." : page.town ? "The weather gadget asks open-meteo.com about \u201c" + page.town + "\u201d. Nothing else is sent." : "No town is set, so the weather gadget asks nobody."
            PageButton { visible: page.town !== ""; name: "Forget"; onUsed: Settings.set("town", "") }
        }
        SetRow { name: "Remember what you copy"; help: "For Windows + V. It is forgotten when you sign out."; Flip { name: "Remember what you copy"; on: Settings.all.clips ?? true; onUsed: Settings.set("clips", !on) } }
        SetRow { name: "Disk lock"; help: page.disk === "On" ? "Files stay unreadable without your password." : "Anyone who takes the disk out can read your files. This is chosen when GlOS is installed."; PageText { faint: true; text: page.disk } }
        SetRow {
            visible: page.disk === "On"
            name: "Recovery key"
            bad: page.wrong !== ""
            help: page.wrong || (page.key ? "Write it down or take a photo. The one before no longer works." : "Opens the disk if you forget your password. A new key replaces the one you have.")
            PageButton { visible: !page.key; enabled: !renew.running; name: renew.running ? "Making it\u2026" : "New key"; onUsed: renew.running = true }
        }
        PageText { visible: page.key !== ""; width: parent.width; height: 48; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; size: 24; strong: true; wrapMode: Text.NoWrap; fontSizeMode: Text.HorizontalFit; font.features: ({ tnum: 1 }); text: page.key }
    }
}
