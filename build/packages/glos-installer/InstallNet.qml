import QtQuick
import Quickshell
import GlOS

InstallPage {
    id: page
    title: "Connect to the internet"
    sub: "GlOS installs without it too, so you can skip this."
    property string asking: ""
    property string wrong: ""
    readonly property var nets: !Machine.wifiOn ? [] : Machine.wifi.networks.values.filter(n => n.name).sort((a, b) => b.connected - a.connected || b.known - a.known || Machine.bars(b) - Machine.bars(a) || a.name.localeCompare(b.name)).slice(0, 20)
    Binding { target: Machine.wifi; property: "scannerEnabled"; value: true; when: Machine.wifi !== null }

    Flickable {
        anchors.fill: parent
        contentHeight: rows.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: rows
            width: parent.width
            spacing: 6
            Rectangle {
                visible: Machine.cable !== null || !Machine.wifi || !Machine.wifiOn
                width: parent.width; height: 48; radius: 14
                color: Machine.cable ? Plan.picked : Plan.card
                PageText { x: 16; anchors.verticalCenter: parent.verticalCenter; size: 15; strong: true; text: Machine.cable ? "Cable" : !Machine.wifi ? "No Wi-Fi was found in this computer" : "Wi-Fi is off" }
                PageText { visible: Machine.cable !== null; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } size: 14; text: "Connected" }
                PageButton { visible: !Machine.cable && Machine.wifi !== null; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: "Turn on"; onUsed: Machine.flipWifi() }
            }
            Repeater {
                model: ScriptModel { objectProp: "name"; values: page.nets }
                Rectangle {
                    id: net
                    required property var modelData
                    readonly property bool asked: page.asking === modelData.name && !modelData.connected
                    width: rows.width; height: asked ? 92 : 48; radius: 14
                    color: modelData.connected ? Plan.picked : Plan.card
                    Connections { target: net.modelData; function onConnectionFailed() { page.wrong = net.modelData.name; if (!Machine.isOpen(net.modelData)) page.asking = net.modelData.name; } }
                    Press {
                        width: parent.width; height: 48
                        name: net.modelData.name
                        onUsed: {
                            page.wrong = "";
                            if (net.modelData.connected || net.modelData.stateChanging) return;
                            if (net.modelData.known || Machine.isOpen(net.modelData)) net.modelData.connect();
                            else page.asking = net.asked ? "" : net.modelData.name;
                        }
                        Rectangle { anchors.fill: parent; radius: 14; visible: parent.lit; color: Tone.under }
                        PageText { x: 16; width: parent.width - 260; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; size: 15; strong: true; text: net.modelData.name }
                        PageText {
                            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                            size: 14
                            color: page.wrong === net.modelData.name ? Tone.wrong : Tone.ink
                            text: page.wrong === net.modelData.name ? "It did not connect. Check the password." : net.modelData.connected ? "Connected" : net.modelData.stateChanging ? "Connecting\u2026" : Machine.isOpen(net.modelData) ? "Open to anyone" : net.modelData.known ? "Saved" : "Needs a password"
                        }
                    }
                    Field { id: word; visible: net.asked; x: 10; y: 50; width: parent.width - 122; height: 32; onPage: true; secret: true; path: Icons.lock; hint: "Password for " + net.modelData.name; onVisibleChanged: { text = ""; if (visible) input.forceActiveFocus(); } onAccepted: join.used(); onEscaped: page.asking = "" }
                    PageButton { id: join; visible: net.asked; anchors { right: parent.right; rightMargin: 10 } y: 50; width: 94; height: 32; blue: true; name: "Connect"; enabled: word.text.length >= 8; onUsed: if (enabled) { const p = word.text; page.asking = ""; net.modelData.connectWithPsk(p); } }
                }
            }
            PageText { visible: Machine.wifiOn && page.nets.length === 0; text: "Looking for networks\u2026"; faint: true; size: 14 }
        }
    }
}
