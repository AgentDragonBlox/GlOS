import QtQuick
import Quickshell.Io
import GlOS

InstallPage {
    id: page
    readonly property bool bad: Plan.wrong !== ""
    readonly property var jobs: [["disk", "Preparing the disk"], ["copy", "Copying GlOS"], ["you", "Setting up your account"], ["drivers", "Adding the drivers for this computer"], ["last", "Finishing"]]
    title: bad ? "GlOS was not installed" : "Installing GlOS"
    sub: bad ? (Plan.erased ? (Plan.way === "again" ? "The old GlOS" : "The disk") + " was already erased. You can try again from here." : "Nothing on your computer was changed.") : (Plan.minutes ? "About " + Plan.minutes + (Plan.minutes === 1 ? " minute" : " minutes") + " left. " : "") + "You don\u2019t need to do anything."

    Column {
        visible: !page.bad
        y: 8
        width: parent.width
        Item {
            width: parent.width; height: 46
            PageText { anchors { bottom: parent.bottom; bottomMargin: 6 } size: 17; strong: true; text: page.jobs.find(j => j[0] === Plan.doing)?.[1] ?? "" }
            PageText { anchors { right: parent.right; bottom: parent.bottom } size: 38; font.weight: Font.Light; font.letterSpacing: -1; font.features: { "tnum": 1 } text: Plan.percent + "%" }
        }
        Item { width: 1; height: 8 }
        InstallTube { width: parent.width; height: 28; moving: true; part: Math.max(0.05, Plan.percent / 100); Accessible.role: Accessible.ProgressBar; Accessible.name: "Installing GlOS, " + Plan.percent + "%" }
        Item { width: 1; height: 20 }
        Repeater {
            model: page.jobs
            Item {
                id: job
                required property var modelData
                readonly property bool now: Plan.doing === modelData[0]
                readonly property bool done: Plan.past.includes(modelData[0])
                width: parent.width; height: 36
                InstallDot { anchors.verticalCenter: parent.verticalCenter; now: job.now; done: job.done }
                PageText { x: 29; anchors.verticalCenter: parent.verticalCenter; size: 15; font.weight: job.now ? Font.DemiBold : Font.Medium; text: job.modelData[1] }
            }
        }
    }

    // What happened, for whoever has to find out why.
    FileView { id: log; path: "/run/glos-install.log"; printErrors: false }
    onBadChanged: if (bad) log.reload()
    Column {
        visible: page.bad
        width: parent.width
        spacing: 14
        PageText { width: parent.width; size: 15; text: Plan.wrong }
        Row {
            spacing: 8
            PageButton { height: 32; blue: true; name: "Try again"; onUsed: { Plan.at = "steps"; Plan.step = 5; Plan.look(); } }
            PageButton { height: 32; name: "Change something"; onUsed: { Plan.at = "steps"; Plan.step = 2; } }
        }
        Rectangle {
            visible: words.text !== ""
            width: parent.width; height: 210; radius: 14
            color: Tone.night ? Qt.rgba(0, 0, 0, 0.4) : Qt.rgba(1, 1, 1, 0.6)
            clip: true
            PageText { id: words; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 } font.family: "JetBrains Mono"; size: 11.5; wrapMode: Text.WrapAnywhere; text: log.loaded ? log.text().trim().split("\n").slice(-11).join("\n") : "" }
        }
    }
}
