import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

SetPage {
    id: page
    title: "Internet"
    help: Machine.online ? (Machine.wires ? "You are online." : "Connected, but the internet does not answer.") : Machine.wifi && !Machine.wifiOn ? "Wi-Fi is off." : "You are not connected."

    // From this computer to the internet, and where it stops.
    Rectangle {
        id: card
        width: parent.width; height: 118
        radius: 13
        color: Tone.card
        Row {
            id: way
            anchors.centerIn: parent
            readonly property real line: Math.max(20, (card.width - 36 - 3 * 104) / 2 + 12)
            readonly property var stops: [
                { kind: "laptop", name: "This computer", under: Machine.online ? "Connected" : "Offline", on: true },
                { kind: "router", name: Machine.network?.name ?? (Machine.cable ? "Cable" : "Wi-Fi"), under: Machine.network ? ["", "Weak signal", "Fair signal", "Good signal", "Strong signal"][Machine.signal] : Machine.cable ? "Plugged in" : Machine.wifi && !Machine.wifiOn ? "Off" : "Not connected", on: Machine.online },
                { kind: "globe", name: "Internet", under: Machine.online && Machine.wires ? "Working" : "Out of reach", on: Machine.online && Machine.wires }
            ]
            spacing: -6
            Repeater {
                model: 5
                Item {
                    id: part
                    required property int index
                    readonly property var stop: way.stops[index / 2]
                    readonly property bool on: way.stops[Math.ceil(index / 2)].on
                    width: index % 2 ? way.line : 104; height: 96
                    Rectangle {
                        visible: part.index % 2 === 1 && part.on
                        y: 25; width: parent.width; height: 5; radius: 3
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#b9ecff" }
                            GradientStop { position: 0.5; color: "#2f9fe8" }
                            GradientStop { position: 1; color: "#6fd0f8" }
                        }
                    }
                    Row {
                        visible: part.index % 2 === 1 && !part.on
                        y: 25; spacing: 6
                        Repeater { model: Math.floor(way.line / 12); Rectangle { width: 6; height: 5; radius: 2; color: Tone.off } }
                    }
                    Column {
                        visible: part.index % 2 === 0
                        width: parent.width
                        Image { anchors.horizontalCenter: parent.horizontalCenter; width: 60; height: 56; opacity: part.stop?.on ? 1 : 0.5; source: part.stop ? "icons/set-" + part.stop.kind + ".png" : ""; sourceSize: Qt.size(160, 150) }
                        Item { width: 1; height: 5 }
                        PageText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; strong: true; text: part.stop?.name ?? "" }
                        PageText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; faint: true; text: part.stop?.under ?? "" }
                    }
                }
            }
        }
    }

    SetGroup {
        SetRow { visible: Machine.wifi !== null; name: "Wi-Fi"; Flip { name: "Wi-Fi"; on: Machine.wifiOn; onUsed: Machine.flipWifi() } }
        SetRow { visible: Machine.wifi !== null; name: "Move to stronger Wi-Fi"; help: "When this one is weak and one you used before is much stronger."; Flip { name: "Move to stronger Wi-Fi"; on: Settings.all.wifiRoam ?? true; onUsed: Settings.set("wifiRoam", !on) } }
        SetRow { visible: Machine.wifi !== null || Machine.radio !== null; name: "Flight mode"; help: "Turns off everything wireless."; Flip { name: "Flight mode"; on: Machine.flight; onUsed: Machine.setFlight(!on) } }
        SetRow { visible: Machine.wifi === null; name: "Wi-Fi"; help: "No Wi-Fi was found in this computer."; PageText { faint: true; text: "Not here" } }
    }

    Binding { target: Machine; property: "listsToo"; value: page.visible }
    property string asking: ""
    property string wrong: ""
    SetGroup {
        title: "Networks nearby"
        visible: Machine.wifiOn
        Repeater {
            model: ScriptModel {
                objectProp: "name"
                values: !Machine.wifiOn ? [] : Machine.wifi.networks.values.filter(n => n.name).sort((a, b) => b.connected - a.connected || b.known - a.known || Machine.bars(b) - Machine.bars(a) || a.name.localeCompare(b.name)).slice(0, 12)
            }
            Column {
                id: net
                required property var modelData
                readonly property bool asked: page.asking === modelData.name
                width: parent.width
                Connections { target: net.modelData; function onConnectionFailed() { page.wrong = net.modelData.name; if (!Machine.isOpen(net.modelData)) page.asking = net.modelData.name; } }
                SetRow {
                    y: net.y > 0 ? 2 : 0
                    name: net.modelData.name
                    bad: page.wrong === net.modelData.name
                    help: bad ? "It did not connect. Check the password." : net.modelData.connected ? "" : Machine.isOpen(net.modelData) ? "Open to anyone. Avoid banking here." : net.modelData.known ? "Used before" : ""
                    PageButton { visible: net.modelData.known && !net.modelData.connected; name: "Forget"; onUsed: net.modelData.forget() }
                    PageText { anchors.verticalCenter: parent.verticalCenter; visible: net.modelData.connected || net.modelData.stateChanging; faint: true; text: net.modelData.connected ? "Connected" : "Connecting\u2026" }
                    PageButton {
                        visible: !net.modelData.stateChanging
                        name: net.modelData.connected ? "Disconnect" : "Connect"
                        onUsed: {
                            page.wrong = "";
                            if (net.modelData.connected) net.modelData.disconnect();
                            else if (net.modelData.known || Machine.isOpen(net.modelData)) Machine.join(net.modelData);
                            else page.asking = net.asked ? "" : net.modelData.name;
                        }
                    }
                }
                Row {
                    visible: net.asked
                    spacing: 8
                    bottomPadding: 10
                    Field { id: password; width: net.width - 100; onPage: true; secret: true; path: Icons.lock; hint: "Password for " + net.modelData.name; onVisibleChanged: { text = ""; if (visible) input.forceActiveFocus(); } onAccepted: join.used(); onEscaped: page.asking = "" }
                    PageButton { id: join; blue: true; height: 30; width: 92; name: "Connect"; enabled: password.text.length >= 8; onUsed: if (enabled) { const p = password.text; page.asking = ""; Machine.join(net.modelData, p); } }
                }
            }
        }
    }

    // ---- VPN
    property var tunnels: []
    property string note: ""
    Process {
        id: list
        running: true
        command: ["nmcli", "-t", "-e", "no", "-f", "UUID,TYPE,ACTIVE,NAME", "connection"]
        stdout: StdioCollector { onStreamFinished: page.tunnels = text.split("\n").map(l => l.split(":")).filter(l => l[1] === "vpn" || l[1] === "wireguard").map(l => ({ id: l[0], on: l[2] === "yes", name: l.slice(3).join(":") })) }
    }
    Process { id: turn; onExited: code => { page.note = code ? "That did not work." : ""; list.running = true; } }
    Process {
        id: files
        command: ["sh", "-c", 'find "$HOME" -maxdepth 3 -name "*.conf" -not -path "*/.*" -size -20k -exec grep -l "^\\[Interface\\]" {} + 2>/dev/null; true']
        stdout: StdioCollector { onStreamFinished: { chooser.rows = text.split("\n").filter(l => l).map(p => ({ name: p.split("/").pop(), note: p.split("/").slice(-2, -1)[0], value: p })); chooser.open = true; } }
    }
    SetGroup {
        SetRow { name: "VPN"; bad: page.note !== ""; help: page.note || "A private connection to work or school."; PageButton { name: "Add"; onUsed: files.running = true } }
        Repeater {
            model: page.tunnels
            SetRow {
                id: tunnel
                required property var modelData
                name: modelData.name
                PageButton { name: "Remove"; visible: !tunnel.modelData.on; onUsed: { turn.command = ["nmcli", "connection", "delete", "uuid", tunnel.modelData.id]; turn.running = true; } }
                Flip { anchors.verticalCenter: parent.verticalCenter; name: tunnel.modelData.name; on: tunnel.modelData.on; onUsed: { turn.command = ["nmcli", "connection", on ? "down" : "up", "uuid", tunnel.modelData.id]; turn.running = true; } }
            }
        }
    }
    SetChooser {
        id: chooser
        page: page
        title: "Pick the VPN file"
        none: "Save the WireGuard file you were given in Downloads, then come back here."
        onPicked: value => { turn.command = ["nmcli", "connection", "import", "type", "wireguard", "file", value]; turn.running = true; }
    }
}
