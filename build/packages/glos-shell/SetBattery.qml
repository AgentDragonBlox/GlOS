import GlOS
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

SetPage {
    id: page
    title: "Battery"
    help: !Machine.hasBattery ? "This computer has no battery. It runs from the socket." : Machine.plugged ? "Plugged in." : "Not plugged in."
    Process { id: tell; onExited: Machine.askLimit() }

    Rectangle {
        visible: Machine.hasBattery
        width: parent.width; height: 78
        radius: 13
        color: Tone.card
        Slab {
            id: tube
            x: 18; y: 16
            width: parent.width - 36 - 9 - 20 - words.width; height: 46
            radius: 15
            high: Tone.well
            dent: Qt.vector3d(2, 5, 0.35)
            ring: Qt.vector2d(1, 0.35)
            Slab {
                x: 4; y: 4
                width: Math.max(22, (tube.width - 8) * Machine.charge / 100); height: 38
                radius: 11
                glossy: true
                readonly property bool low: Machine.charge <= 15 && !Machine.charging
                high: low ? "#ffb59c" : "#c4f59c"; upper: low ? "#ea5a3a" : "#63c94b"; lower: low ? "#cf3c1f" : "#37a833"; base: low ? "#f58a6a" : "#7fdc5c"
                lit: Qt.vector3d(1, 1, 0.9)
            }
            Rectangle {
                x: 10; y: 5; width: parent.width - 20; height: 14; radius: 8
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.65) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.08) }
                }
            }
        }
        Rectangle { x: tube.x + tube.width + 3; y: 30; width: 6; height: 18; radius: 3; color: Tone.night ? "#5b7690" : "#8fa9bd" }
        Column {
            id: words
            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
            width: Math.max(96, left.implicitWidth)
            Row {
                spacing: 9
                PageText { id: most; size: 26; strong: true; wrapMode: Text.NoWrap; font.letterSpacing: -0.5; text: Machine.charge + "%" }
                PageText { visible: Machine.watts > 0; anchors.baseline: most.baseline; faint: true; wrapMode: Text.NoWrap; text: Machine.watts + " W" }
            }
            PageText { id: left; faint: true; wrapMode: Text.NoWrap; text: Machine.left || (Machine.charging ? "Charging" : "Working out the time") }
        }
    }
    SetGroup {
        SetRow {
            name: "Power"
            help: Machine.hasBattery ? "Saver dims the screen and slows the processor. Fast suits games." : "Saver is cool and quiet. Fast suits games."
            Choice {
                name: "Power"
                options: [{ value: PowerProfile.PowerSaver, name: "Saver" }, { value: PowerProfile.Balanced, name: "Balanced" }, ...(PowerProfiles.hasPerformanceProfile ? [{ value: PowerProfile.Performance, name: "Fast" }] : [])]
                value: PowerProfiles.profile
                onPicked: v => PowerProfiles.profile = v
            }
        }
        SetRow { visible: Machine.hasBattery; name: "Show the charge on the taskbar"; Flip { name: "Show the charge on the taskbar"; on: Desk.cellSays; onUsed: Settings.set("barCharge", !on) } }
        SetRow { visible: Machine.hasBattery; name: "Save power when it runs low"; help: "From 20% down, until you plug in."; Flip { name: "Save power when it runs low"; on: Settings.all.saveLow ?? true; onUsed: Settings.set("saveLow", !on) } }
        SetRow { visible: Machine.hasBattery; name: "Lighter glass on battery"; help: "Glass shows the wallpaper, not the windows behind it."; Flip { name: "Lighter glass on battery"; on: Settings.all.glassLight ?? true; onUsed: Settings.set("glassLight", !on) } }
        SetRow { visible: Machine.limit > 0; name: "Stop charging at 80%"; help: "Keeps the battery healthy for longer."; Flip { name: "Stop charging at 80%"; on: Machine.limit <= 80; onUsed: { tell.command = ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "charge", on ? "100" : "80"]; tell.running = true; } } }
    }
    SetGroup {
        title: "When you are away"
        SetRow {
            name: "Screen off"
            help: "Films and games keep it on."
            Choice { name: "Screen off"; options: [{ value: 5, name: "5 min" }, { value: 10, name: "10 min" }, { value: 30, name: "30 min" }, { value: 0, name: "Never" }]; value: Settings.all.screenOff ?? (Machine.virtual ? 0 : 10); onPicked: v => Settings.set("screenOff", v) }
        }
        SetRow {
            name: "Sleep"
            help: "Apps stay open. Uses almost no power."
            Choice { name: "Sleep"; options: [{ value: 15, name: "15 min" }, { value: 30, name: "30 min" }, { value: 60, name: "1 hour" }, { value: 0, name: "Never" }]; value: Settings.all.sleepAfter ?? (Machine.virtual ? 0 : 30); onPicked: v => Settings.set("sleepAfter", v) }
        }
        SetRow { name: "Lock when you come back"; help: "Asks for your password. Windows key + L locks at once."; Flip { name: "Lock when you come back"; on: Settings.all.lockBack ?? true; onUsed: Settings.set("lockBack", !on) } }
    }
    SetGroup {
        title: "Power button"
        readonly property var does: [{ value: "sleep", name: "Sleep" }, { value: "dark", name: "Screen off" }, { value: "off", name: "Shut down" }, { value: "none", name: "Nothing" }]
        id: button
        SetRow {
            name: "Press"
            help: Fold.tells ? "Nothing while the laptop is folded back." : ""
            Choice { name: "Press the power button"; options: button.does; value: Desk.button.tap; onPicked: v => Settings.set("powerKey", v) }
        }
        SetRow {
            name: "Hold"
            help: Settings.all.powerTells === false ? "This computer does not say how long it is held." : "For one second."
            Choice { name: "Hold the power button"; options: button.does; value: Desk.button.hold; onPicked: v => Settings.set("powerHold", v) }
        }
    }
}
