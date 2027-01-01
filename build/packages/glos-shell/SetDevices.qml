import GlOS
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

SetPage {
    id: page
    title: "Devices"
    help: "Things connected to this computer."

    property bool adding: false
    property var mice: []
    property string printer: "" // the one that is looked at
    readonly property var chosen: printers.all.find(p => p.name === printer) ?? null
    Printers { id: printers; looking: page.visible }
    FileView { id: driver; path: "/run/glos-printer/now"; watchChanges: true; printErrors: false; onFileChanged: reload(); readonly property var now: loaded ? text().trim().split("\t") : [] }
    function state(p: var): string { return !p.asked ? "" : p.trouble || (!p.answers ? "It does not answer" : p.moving ? "Printing\u2026" : "Ready") }
    // Asks again now and then: paper runs out while people look.
    Timer { running: page.visible && printers.all.length > 0; repeat: true; interval: 5000; onTriggered: { for (const p of printers.all) printers.ask(p.name); } }
    property bool pad: false
    readonly property var mine: Bluetooth.devices.values.filter(d => d.paired).sort((a, b) => b.connected - a.connected || a.name.localeCompare(b.name))
    function kindOf(d: var): string { return /audio|head/.test(d.icon) ? "phones" : /phone/.test(d.icon) ? "phone" : /mouse/.test(d.icon) ? "mouse" : "box" }
    function press(d: var): void { if (d.connected) d.disconnect(); else if (d.paired) d.connect(); else { d.trusted = true; d.pair(); } }
    function word(d: var): string { return d.pairing ? "Adding\u2026" : d.connected ? (d.batteryAvailable ? Math.round(d.battery * 100) + "% charged" : "Connected") : d.state === BluetoothDeviceState.Connecting ? "Connecting\u2026" : d.paired ? "Not connected" : "New" }
    Process {
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const names = JSON.parse(text).mice.map(m => m.name);
                    page.pad = names.some(n => /touchpad|trackpad|synaptics|elan.*(tp|pad)/i.test(n));
                    page.mice = names.filter(n => /mouse/i.test(n));
                } catch (e) {}
            }
        }
    }

    Grid {
        id: cards
        width: parent.width
        columns: width < 420 ? 2 : 4
        spacing: 10
        readonly property real one: (width - (columns - 1) * spacing) / columns
        Repeater {
            model: page.mine.slice(0, 7)
            SetCard { required property var modelData; width: cards.one; kind: page.kindOf(modelData); name: modelData.name; under: page.word(modelData); onUsed: page.press(modelData) }
        }
        SetCard { visible: page.mice.length > 0; width: cards.one; kind: "mouse"; name: "Mouse"; under: "Connected"; enabled: false }
        Repeater {
            model: printers.all
            SetCard { required property var modelData; width: cards.one; kind: "printer"; name: modelData.says; under: page.state(modelData); chosen: page.printer === modelData.name; onUsed: page.printer = chosen ? "" : modelData.name }
        }
        SetCard { visible: Machine.radio !== null; width: cards.one; kind: "add"; name: "Add a device"; under: page.adding ? "Looking\u2026" : "Bluetooth"; chosen: page.adding; onUsed: { if (!Machine.bluetoothOn) Machine.flipBluetooth(); page.adding = !page.adding; } }
    }
    Binding { target: Machine.radio; property: "discovering"; value: true; when: page.adding && Machine.bluetoothOn; restoreMode: Binding.RestoreBindingOrValue }
    SetGroup {
        id: about
        visible: page.chosen !== null
        title: page.chosen?.says ?? ""
        readonly property var inks: page.chosen?.inks ?? []
        Item {
            visible: about.inks.length > 0
            width: parent.width; height: tubes.height + 26
            InkTubes { id: tubes; anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter } inks: about.inks }
        }
        SetRow { name: page.chosen ? page.state(page.chosen) : ""; help: page.chosen?.place ?? ""; bad: false; PageButton { name: test.done ? "Sent" : "Print a test page"; enabled: (page.chosen?.answers ?? false) && !test.done; onUsed: { test.restart(); printers.send(page.printer, ["/usr/share/glos/test-page.pdf"], ({ "print-scaling": "fit" }), "Test page"); } } }
        SetRow { visible: printers.all.length > 1; name: "Usual printer"; help: "Apps offer it first."; Flip { name: "Usual printer"; on: page.chosen?.usual ?? false; onUsed: if (!on) printers.choose(page.printer) } }
        SetRow { visible: (page.chosen?.page ?? "") !== ""; name: "The printer's own page"; help: "Its Wi-Fi, and everything else it can do."; PageButton { name: "Open"; onUsed: Qt.openUrlExternally(page.chosen.page) } }
        SetRow { visible: page.chosen?.cable ?? false; name: "Not here any more?"; PageButton { name: "Remove"; onUsed: { Quickshell.execDetached(["lpadmin", "-x", page.printer]); printers.forget(page.printer); page.printer = ""; again.restart(); } } }
        Timer { id: test; readonly property bool done: running; interval: 3000 }
    }
    Timer { id: again; interval: 800; onTriggered: { printers.looking = false; printers.looking = Qt.binding(() => page.visible); } }
    Connections { target: driver; function onNowChanged() { if (driver.now[0] === "ready") again.restart(); } }
    SetGroup {
        visible: rows0.on || getting.on
        title: "Printers"
        SetRow { id: getting; readonly property string step: driver.now[0] ?? ""; readonly property bool on: step === "get" || step === "wait" || step === "none"; visible: on; name: driver.now[1] ?? ""; help: step === "get" ? "Getting its driver\u2026" : step === "wait" ? "Its driver comes when you are online." : "There is no driver for this printer." }
        SetRow { id: rows0; readonly property bool on: printers.looked && printers.all.length === 0 && !getting.on; visible: on; name: "No printer found"; help: "Switch it on, on the same Wi-Fi or with a cable. It appears by itself." }
    }
    SetGroup {
        title: "Found nearby"
        visible: page.adding && Machine.bluetoothOn
        SetRow { visible: near.count === 0; name: "Looking\u2026"; help: "Switch on the device you want to add, and set it to pair." }
        Repeater {
            id: near
            model: ScriptModel { values: page.adding ? Bluetooth.devices.values.filter(d => !d.paired && d.deviceName) : [] }
            SetRow { id: found; required property var modelData; name: modelData.name; PageButton { name: found.modelData.pairing ? "Adding\u2026" : "Add"; onUsed: page.press(found.modelData) } }
        }
    }
    SetGroup {
        SetRow { visible: Machine.radio !== null; name: "Bluetooth"; help: "For headphones, phones, mice and more."; Flip { name: "Bluetooth"; on: Machine.bluetoothOn; onUsed: Machine.flipBluetooth() } }
        SetRow { visible: Machine.radio === null; name: "Bluetooth"; help: "No Bluetooth was found in this computer."; PageText { faint: true; text: "Not here" } }
    }
    SetGroup {
        title: page.pad ? "Mouse and touchpad" : "Mouse"
        SetRow { name: "Pointer speed"; Range { readonly property int speed: Settings.all.pointerSpeed ?? 50; name: "Pointer speed"; width: page.width < 440 ? 150 : 262; value: speed; now: speed < 34 ? "Slow" : speed < 67 ? "Medium" : "Fast"; onMoved: v => Settings.set("pointerSpeed", Math.round(v)) } }
        SetRow { visible: page.pad; name: "Tap to click"; help: "Tap the touchpad instead of pressing it."; Flip { name: "Tap to click"; on: Settings.all.tapClick ?? true; onUsed: Settings.set("tapClick", !on) } }
        SetRow { visible: page.pad && (Settings.all.tapClick ?? true); name: "Tap and drag"; help: "Tap, touch again and move."; Flip { name: "Tap and drag"; on: Settings.all.tapDrag ?? false; onUsed: Settings.set("tapDrag", !on) } }
        SetRow { visible: page.pad; name: "Scrolling speed, touchpad"; help: "Quick swipes always go further."; Range { readonly property int speed: Settings.all.padSpeed ?? 50; name: "Scrolling speed, touchpad"; width: page.width < 440 ? 150 : 262; value: speed; now: speed < 34 ? "Slow" : speed < 67 ? "Medium" : "Fast"; onMoved: v => Settings.set("padSpeed", Math.round(v)) } }
        SetRow { visible: page.pad; name: "Natural scrolling, touchpad"; help: "The page follows your fingers."; Flip { name: "Natural scrolling, touchpad"; on: Settings.all.padScroll ?? true; onUsed: Settings.set("padScroll", !on) } }
        SetRow { name: page.pad ? "Natural scrolling, mouse" : "Natural scrolling"; help: "The page follows the wheel."; Flip { name: "Natural scrolling, mouse"; on: Settings.all.naturalScroll ?? false; onUsed: Settings.set("naturalScroll", !on) } }
    }

    SetGroup {
        SetRow { name: "Keyboard"; help: Boards.called(Boards.main) + (Boards.second ? " and " + Boards.called(Boards.second) : ""); PageButton { name: "Change"; onUsed: page.lead("Language/Keyboards") } }
        SetRow { visible: KeyLight.here; name: "Keyboard light"; Range { name: "Keyboard light"; width: page.width < 440 ? 150 : 262; value: KeyLight.share; now: KeyLight.now; step: 100 / Math.max(1, Math.min(KeyLight.most, 20)); onMoved: v => KeyLight.set(Math.round(v / 100 * KeyLight.most)) } }
        SetRow { name: "Shortcuts"; help: "Windows + K shows them."; PageButton { name: "Show"; onUsed: Quickshell.execDetached(["qs", "-p", "/usr/share/glos/shell", "ipc", "call", "desk", "guide"]) } }
        SetRow { visible: Fold.touch || Fold.tells; name: "Keyboard on the screen"; help: "It comes when you touch a place to write."; Choice { name: "Keyboard on the screen"; options: [{ value: "folded", name: "Folded back" }, { value: "always", name: "Always" }, { value: "never", name: "Never" }]; value: Fold.keys; onPicked: v => Settings.set("screenKeys", v) } }
    }
}
