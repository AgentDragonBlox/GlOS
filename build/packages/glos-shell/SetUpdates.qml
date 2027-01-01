import GlOS
import QtQuick
import Quickshell.Io

SetPage {
    id: page
    title: "Updates"
    help: Settings.all.updateLook === false ? "GlOS looks only when you ask." : "GlOS looks at every start."
    readonly property int count: Math.max(Updates.ready.length, Settings.all.updatesReady ?? 0)
    readonly property bool busy: Updates.state === "looking" || Updates.state === "installing"
    readonly property string looked: {
        const at = Settings.all.checkedAt;
        if (!at) return "Not looked yet";
        const d = new Date(at), today = new Date().toDateString() === d.toDateString();
        return "Looked " + (today ? "today at " : Qt.formatDate(d, "d MMMM") + " at ") + When.time(d);
    }
    readonly property var chosen: Copies.all.find(c => c.n === Copies.now)
    SetBanner {
        visible: Copies.restart || Copies.now > 0
        picture: "icons/set-shield.png"
        head: Copies.restart ? "Restart to go back" : "This is GlOS from " + Copies.when(page.chosen).replace(/^[TY]/, l => l.toLowerCase())
        text: Copies.restart ? "The version you chose starts the next time you turn the computer on. Your files stay as they are." : "You are only trying it. Keep it, or restart for the newest one."
        PageButton { visible: !Copies.restart; enabled: !Copies.going; blue: true; name: "Keep it"; onUsed: Copies.back(Copies.now) }
        PageButton { blue: Copies.restart; name: "Restart"; onUsed: Copies.startAgain() }
    }
    SetBanner {
        visible: !Copies.restart && !Copies.now
        picture: ["failed", "offline", "untrusted", "nowhere"].includes(Updates.state) || Updates.since || page.count > 0 || !Settings.all.checkedAt ? "icons/set-shield.png" : "icons/set-done.png"
        head: Updates.state === "installing" ? "Installing updates" : Updates.state === "looking" ? "Looking for updates" : Updates.state === "restart" ? "Restart to finish" : Updates.state === "failed" ? "The update did not finish" : Updates.state === "offline" ? "No answer from the internet"
            : Updates.state === "untrusted" ? "This update could not be trusted" : Updates.state === "nowhere" ? "No updates yet"
            : page.count ? (Updates.level === "critical" ? "Critical security update" : Updates.level === "important" ? "Important security update" : "Update available") : Settings.all.checkedAt ? "GlOS is up to date" : "See if anything is new"
        text: Updates.state === "installing" ? Updates.now + "\u2026 You can keep working, but leave the computer on." : Updates.state === "restart" ? "The new version starts the next time you turn the computer on." : Updates.state === "failed" ? "Check the connection and the free space, then try again."
            : Updates.state === "untrusted" ? "Its signature is wrong, so nothing was changed. Try again tomorrow." : Updates.state === "nowhere" ? "GlOS is not online yet. Updates come here once it is."
            : Updates.left && page.count ? "You went back from this version. A newer one comes when it has passed the tests."
            : Updates.repairs.length && page.count ? "Closes security holes in " + Updates.repaired() + "."
            : Updates.since && !page.count ? "Nothing newer has passed the tests since " + Qt.formatDate(new Date(Updates.since), "d MMMM") + "." : page.looked
        part: Updates.state === "installing" ? Updates.part : 0
        PageButton { visible: !page.busy && Updates.state !== "restart" && Updates.state !== "nowhere"; blue: page.count === 0; name: page.count ? "Look again" : "Check now"; onUsed: Updates.check() }
        PageButton { visible: Updates.state === "restart"; blue: true; name: "Restart"; onUsed: Copies.startAgain() }
        PageButton { visible: !page.busy && page.count > 0 && Updates.state !== "restart"; blue: true; name: "Install"; onUsed: Updates.install() }
    }
    SetGroup {
        SetRow { name: "Version"; PageText { strong: true; text: "GlOS " + (/^VERSION_ID="?([\w.]+)/m.exec(named.text())?.[1] ?? "") } }
        FileView { id: named; path: "/usr/share/glos/os-release"; blockLoading: true; printErrors: false }
        SetRow { name: "Look for updates"; help: "At every start. While it stays on, security every day and the rest every week."; Flip { name: "Look for updates"; on: Settings.all.updateLook ?? true; onUsed: Settings.set("updateLook", !on) } }
        SetRow { name: "Install security updates automatically"; help: "Critical ones right away, others after a week without updates."; Flip { name: "Install security updates automatically"; on: Updates.alone; onUsed: Updates.leave(!on) } }
    }
    SetGroup {
        title: "Ready to install"
        visible: Updates.ready.length > 0 && !Copies.restart && !Copies.now
        SetRow { name: Updates.ready.slice(0, 3).join(", ") + (Updates.ready.length > 3 ? " and " + (Updates.ready.length - 3) + " more" : "") }
    }
    SetGroup {
        title: "Firmware"
        SetRow {
            name: "This computer and what is plugged in"; bad: firmware.wrong !== ""
            help: firmware.wrong || (firmware.installed ? "Installed." + (firmware.restart ? " Restart to finish." : "") : firmware.running ? (firmware.command[1] === "look" ? "Looking\u2026" : "Installing\u2026 Leave the computer on.") : !firmware.looked ? "Updates from its maker." : firmware.all.length ? "Updates are available." : "Everything is up to date.")
            PageButton { enabled: !firmware.running; name: "Look"; onUsed: firmware.go("look") }
        }
        Repeater {
            model: firmware.all
            SetRow { id: part; required property var modelData; name: modelData.name + ", " + modelData.next; help: modelData.words || "Now " + modelData.now + "."; PageButton { enabled: !firmware.running; blue: true; name: "Install"; onUsed: { firmware.restart = part.modelData.restart; firmware.go("install", part.modelData.id); } } }
        }
        Process {
            id: firmware
            property var all: []
            property bool looked: false
            property bool installed: false
            property bool restart: false
            property string wrong: ""
            function go(...words): void { wrong = ""; installed = false; command = ["/usr/lib/glos/glos-firmware", ...words]; running = true; }
            stdout: SplitParser {
                onRead: line => {
                    const got = JSON.parse(line);
                    firmware.wrong = got.failed ?? "";
                    if (got.all) { firmware.all = got.all; firmware.looked = true; }
                    if (got.ok) { firmware.installed = true; firmware.all = firmware.all.filter(d => d.id !== firmware.command[2]); }
                }
            }
        }
    }
    SetGroup {
        title: "Go back to an earlier day"
        visible: Copies.all.length > 0 && !Copies.restart && !Copies.now
        Repeater {
            model: Copies.all
            SetRow {
                required property var modelData
                required property int index
                name: Copies.when(modelData)
                help: modelData.why === "Before an update" && Copies.all.findIndex(c => c.why === "Before an update") === index ? "Before the last update" : modelData.why === "Before going back" ? "You went back from this one" : modelData.why
                PageButton { enabled: !Copies.going && !page.busy; name: Copies.going === modelData.n ? "Going back\u2026" : "Go back"; onUsed: Copies.back(modelData.n) }
            }
        }
    }
    PageText { visible: Copies.wrong !== ""; x: 14; width: parent.width - 28; color: Tone.wrong; text: Copies.wrong }
    PageText { visible: Copies.all.length > 0 && !Copies.restart && !Copies.now; x: 14; width: parent.width - 28; faint: true; text: "GlOS keeps a copy of itself before every change. Your files stay as they are. If the computer does not start, choose Earlier versions in the start-up menu." }
}
