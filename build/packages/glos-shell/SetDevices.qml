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
    property bool pad: false
    readonly property var mine: Bluetooth.devices.values.filter(d => d.paired).sort((a, b) => b.connected - a.connected)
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
        SetCard { visible: Machine.radio !== null; width: cards.one; kind: "add"; name: "Add a device"; under: page.adding ? "Looking\u2026" : "Bluetooth"; chosen: page.adding; onUsed: { if (!Machine.bluetoothOn) Machine.flipBluetooth(); page.adding = !page.adding; } }
    }
    Binding { target: Machine.radio; property: "discovering"; value: true; when: page.adding && Machine.bluetoothOn; restoreMode: Binding.RestoreBindingOrValue }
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
        SetRow { name: "Scroll like a phone"; help: "The page follows your fingers."; Flip { name: "Scroll like a phone"; on: Settings.all.naturalScroll ?? false; onUsed: Settings.set("naturalScroll", !on) } }
    }

    // ---- Keyboards, by the names the system knows them by
    property var boards: []
    readonly property string board: Settings.all.keyboard ?? "us"
    Process {
        running: true
        command: ["awk", "/^! /{part=$2;next} part==\"layout\"&&NF{k=$1;$1=\"\";print k\"\\t\"substr($0,2)} part==\"variant\"&&NF{k=$1;l=$2;sub(/:$/,\"\",l);$1=\"\";$2=\"\";print l\":\"k\"\\t\"substr($0,3)}", "/usr/share/X11/xkb/rules/evdev.lst"]
        stdout: StdioCollector { onStreamFinished: page.boards = text.split("\n").filter(l => l && !l.startsWith("custom")).map(l => l.split("\t")).map(l => ({ value: l[0], name: l[1] })).sort((a, b) => a.name.localeCompare(b.name)) }
    }
    SetGroup {
        SetRow { name: "Keyboard"; help: page.boards.find(b => b.value === page.board)?.name ?? ""; PageButton { name: "Change"; onUsed: keys.open = true } }
        SetRow { visible: Fold.touch || Fold.tells; name: "Keyboard on the screen"; help: "It comes when you touch a place to write."; Choice { name: "Keyboard on the screen"; options: [{ value: "folded", name: "Folded back" }, { value: "always", name: "Always" }, { value: "never", name: "Never" }]; value: Fold.keys; onPicked: v => Settings.set("screenKeys", v) } }
    }
    SetChooser { id: keys; page: page; title: "Keyboard"; none: "No keyboard by that name."; rows: page.boards; value: page.board; onPicked: value => Settings.set("keyboard", value) }
}
