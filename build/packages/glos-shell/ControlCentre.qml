import GlOS
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Wayland

// The Control Centre: switches and sliders, on the same glass as the start menu.
MenuWindow {
    id: menu

    property string page: "" // "", "wifi" or "bluetooth"

    name: "control"
    anchors { right: true; bottom: true }
    margins.bottom: 51 + Desk.rise
    mask: overBar
    implicitWidth: 387; implicitHeight: 429
    firstFocus: keys
    onVisibleChanged: { page = ""; if (visible) Machine.readLamp() }

    Item {
        x: 39; y: 38
        width: 324; height: 352

        Sheet { anchors.fill: parent }
        Item {
            id: keys
            focus: true
            Keys.onEscapePressed: menu.page ? menu.page = "" : Desk.close()
        }

        Item {
            anchors.fill: parent
            visible: menu.page === ""

            Grid {
                x: 15; y: 15
                columns: 2; spacing: 8
                Tile {
                    width: 143
                    name: Machine.wifi ? "Wi-Fi" : "Internet"
                    path: Machine.wifi ? Icons.wifi : Icons.cable
                    on: Machine.wifi ? Machine.wifiOn : Machine.online
                    now: Machine.network ? Machine.network.name : Machine.wifi && !Machine.wifiOn ? "Off" : Machine.cable ? "By cable" : "Not connected"
                    more: Machine.wifi !== null
                    onFlipped: if (Machine.wifi) Machine.flipWifi()
                    onOpened: menu.page = "wifi"
                }
                Tile {
                    width: 143
                    name: "Bluetooth"; path: Icons.blue
                    on: Machine.bluetoothOn
                    now: !Machine.radio ? "Not in this PC" : !on ? "Off" : Machine.gadget ? Machine.gadget.name : "On"
                    more: Machine.radio !== null
                    onFlipped: Machine.flipBluetooth()
                    onOpened: menu.page = "bluetooth"
                }
                Tile {
                    width: 143
                    name: "Do not disturb"; path: Icons.moon
                    on: Notices.quiet
                    now: on ? "On" : "Off"
                    onFlipped: Settings.set("quiet", !on)
                }
                Tile {
                    width: 143
                    name: "Night light"; path: Icons.sun
                    on: Machine.warm
                    now: on ? "On" : "Off"
                    onFlipped: Settings.set("nightLight", !on)
                }
                Tile {
                    width: 143
                    name: "Tile windows"; path: Icons.grid
                    on: Machine.tiled
                    now: on ? "On" : "Off"
                    onFlipped: Machine.tileWindows(!on)
                }
                Tile {
                    width: 143
                    name: Machine.hasBattery ? "Battery" : "Power"; path: Machine.hasBattery ? Icons.bat : Icons.plug
                    on: Machine.hasBattery || Machine.saving
                    now: (Machine.hasBattery ? Machine.charge + "%" : Machine.saving ? "Saving" : "Full speed") + (Machine.hasBattery && Machine.saving ? ", saving" : Machine.hasBattery && Machine.charging ? ", charging" : "")
                    onFlipped: Machine.flipSaving()
                }
            }

            Rectangle {
                x: 24; y: 188
                width: 276; height: 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: 0.18; color: Qt.rgba(1, 1, 1, 0.28) }
                    GradientStop { position: 0.82; color: Qt.rgba(1, 1, 1, 0.28) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                }
            }

            Column {
                x: 20; y: 201
                width: 284
                spacing: 15
                Level {
                    width: parent.width
                    name: "Volume"
                    value: Math.min(100, Machine.volume)
                    faded: Machine.muted
                    now: !Machine.speaker ? "No speakers" : Machine.muted ? "Muted" : Machine.volume + "%"
                    onMoved: value => Machine.setVolume(value)
                }
                Level {
                    width: parent.width
                    name: "Brightness"
                    value: Machine.brightness
                    now: Machine.brightness + "%"
                    onMoved: value => Machine.setBrightness(value)
                }
                Level {
                    width: parent.width
                    name: "Glass"
                    value: Look.strength
                    now: value < 25 ? "See-through" : value < 75 ? "Balanced" : "Frosted"
                    onMoved: value => Settings.set("strength", Math.round(value))
                }
            }
        }

        Choices {
            id: wifi
            anchors.fill: parent
            visible: menu.page === "wifi"
            title: "Wi-Fi"
            on: Machine.wifiOn
            empty: on ? "Looking for networks\u2026" : "Wi-Fi is off."
            onBack: menu.page = ""
            onFlipped: Machine.flipWifi()
            property string asking: "" // the network whose password is being typed
            property string wrong: ""
            onVisibleChanged: { asking = ""; wrong = "" }
            // Looking around costs battery, so only while the list is open.
            Binding { target: Machine.wifi; property: "scannerEnabled"; value: wifi.visible; when: Machine.wifi !== null }
            model: ScriptModel {
                objectProp: "name"
                values: !wifi.visible || !wifi.on ? [] : Machine.wifi.networks.values.filter(n => n.name).sort((a, b) => b.connected - a.connected || b.known - a.known || Machine.bars(b) - Machine.bars(a) || a.name.localeCompare(b.name))
            }
            delegate: Item {
                id: row
                required property var modelData
                readonly property bool asked: wifi.asking === modelData.name
                width: ListView.view.width; height: asked ? 88 : 42
                Connections {
                    target: row.modelData
                    function onConnectionFailed(reason) {
                        wifi.wrong = row.modelData.name;
                        if (!Machine.isOpen(row.modelData)) wifi.asking = row.modelData.name;
                    }
                }
                Chosen { anchors.fill: parent; radius: 13; visible: press.lit || row.asked }
                Press {
                    id: press
                    width: parent.width; height: 42
                    name: row.modelData.name
                    onUsed: {
                        wifi.wrong = "";
                        if (row.modelData.connected) row.modelData.disconnect();
                        else if (row.modelData.known || Machine.isOpen(row.modelData)) row.modelData.connect();
                        else wifi.asking = row.asked ? "" : row.modelData.name;
                    }
                }
                Item {
                    x: 12; y: 12
                    width: 18; height: 18
                    Glyph { size: 18; path: Icons.wifi; opacity: 0.25 }
                    Glyph { size: 18; path: [Icons.wifi1, Icons.wifi2 + Icons.wifi1, Icons.wifi][Math.max(0, Machine.bars(row.modelData) - 1)] }
                }
                Words { x: 42; width: parent.width - 42 - state.width - 22; height: 42; lines: 1; elide: Text.ElideRight; text: row.modelData.name }
                Words {
                    id: state
                    anchors { right: parent.right; rightMargin: 12 }
                    height: 42
                    size: 12.5
                    weight: Font.Normal; lines: 1
                    text: wifi.wrong === row.modelData.name ? "Didn\u2019t connect" : row.modelData.connected ? "Connected" : row.modelData.stateChanging ? "Connecting\u2026" : row.modelData.known ? "Saved" : Machine.isOpen(row.modelData) ? "Open" : ""
                }
                Glyph { visible: state.text === ""; anchors { right: parent.right; rightMargin: 14 } y: 14; size: 14; path: Icons.lock }
                Item {
                    visible: row.asked
                    x: 8; y: 44
                    width: parent.width - 16; height: 36
                    Slab { width: parent.width - 86; height: 36; high: Qt.rgba(1, 1, 1, 0.16); ring: Qt.vector2d(0.8, 0.30); lit: Qt.vector3d(1, 0.7, 0.5) }
                    TextInput {
                        id: password
                        property bool shown: false
                        x: 14; width: parent.width - 86 - (text ? 50 : 28); height: 36
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: shown ? TextInput.Normal : TextInput.Password
                        color: "white"; selectionColor: "#2f8fe0"
                        selectByMouse: true
                        clip: true
                        font { family: "Inter Variable"; pointSize: 10.5; weight: Font.Medium }
                        onVisibleChanged: { text = ""; shown = false; if (visible) forceActiveFocus() }
                        onAccepted: join.used()
                        Keys.onEscapePressed: wifi.asking = ""
                        Words { visible: !password.text; height: parent.height; opacity: 0.85; text: wifi.wrong === row.modelData.name ? "Try the password again" : "Password"; weight: Font.Normal }
                    }
                    Press {
                        id: eye
                        visible: password.text !== ""
                        activeFocusOnTab: false
                        x: parent.width - 86 - 33; y: 4
                        width: 28; height: 28
                        name: password.shown ? "Hide the password" : "Show the password"
                        onUsed: password.shown = !password.shown
                        Rectangle { anchors.fill: parent; radius: 14; color: Qt.rgba(1, 1, 1, eye.lit ? 0.2 : 0) }
                        Glyph { anchors.centerIn: parent; size: 17; opacity: password.shown ? 1 : 0.75; path: Icons.eye }
                    }
                    BlueButton {
                        id: join
                        x: parent.width - 80; width: 80; height: 36
                        name: "Connect"
                        enabled: password.text.length >= 8
                        onUsed: if (enabled) { const p = password.text; wifi.asking = ""; wifi.wrong = ""; row.modelData.connectWithPsk(p); }
                    }
                }
            }
        }

        Choices {
            id: bluetooth
            anchors.fill: parent
            visible: menu.page === "bluetooth"
            title: "Bluetooth"
            on: Machine.bluetoothOn
            empty: on ? "Looking for devices\u2026\nSwitch on the one you want to add." : "Bluetooth is off."
            onBack: menu.page = ""
            onFlipped: Machine.flipBluetooth()
            Binding { target: Machine.radio; property: "discovering"; value: true; when: bluetooth.visible && Machine.bluetoothOn; restoreMode: Binding.RestoreBindingOrValue }
            model: ScriptModel {
                values: !bluetooth.visible || !bluetooth.on ? [] : Bluetooth.devices.values.filter(d => d.paired || d.deviceName).sort((a, b) => b.connected - a.connected || b.paired - a.paired || a.name.localeCompare(b.name))
            }
            delegate: Item {
                id: gadget
                required property var modelData
                readonly property var device: modelData
                width: ListView.view.width; height: 42
                Chosen { anchors.fill: parent; radius: 13; visible: use.lit }
                Press {
                    id: use
                    anchors.fill: parent
                    name: gadget.device.name
                    onUsed: {
                        if (gadget.device.connected) gadget.device.disconnect();
                        else if (gadget.device.paired) gadget.device.connect();
                        else { gadget.device.trusted = true; gadget.device.pair(); }
                    }
                }
                Glyph { x: 12; y: 12; size: 18; path: gadget.device.icon.startsWith("audio") ? Icons.phones : Icons.blue }
                Words { x: 42; width: parent.width - 42 - how.width - 22; height: 42; lines: 1; elide: Text.ElideRight; text: gadget.device.name }
                Words {
                    id: how
                    anchors { right: parent.right; rightMargin: 12 }
                    height: 42
                    size: 12.5
                    weight: Font.Normal; lines: 1
                    text: gadget.device.pairing ? "Adding\u2026" : gadget.device.connected ? (gadget.device.batteryAvailable ? Math.round(gadget.device.battery * 100) + "%" : "Connected") : gadget.device.state === BluetoothDeviceState.Connecting ? "Connecting\u2026" : gadget.device.paired ? "Saved" : "Add"
                }
            }
        }
    }
}
