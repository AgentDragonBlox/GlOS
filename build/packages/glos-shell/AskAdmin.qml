import GlOS
import QtQuick
import Quickshell
import Quickshell.Services.Polkit
import Quickshell.Wayland

// Asks for the password when something wants to change the whole computer. The rest of the screen waits behind a soft veil.
Scope {
    id: ask
    PolkitAgent { id: agent }
    Binding { target: Desk; property: "asking"; value: agent.isActive }
    readonly property var flow: agent.flow
    readonly property bool refused: flow?.failed ?? false
    onRefusedChanged: if (refused) Sounds.play("no")
    // Somebody without a password is never really asked, so then it stays silent.
    readonly property bool waits: agent.isActive && (flow?.isResponseRequired ?? false)
    property bool asked: false
    onWaitsChanged: if (waits && !asked) { asked = true; Sounds.play("ask"); }
    Connections { target: agent; function onIsActiveChanged() { if (!agent.isActive) ask.asked = false } }
    // In plain words for what GlOS itself asks. Other programs bring their own sentence.
    readonly property string what: /^net\.reactivated\.fprint/.test(flow?.actionId ?? "") ? "Then your fingers can be changed." : flow?.actionId === "org.glos.admin" ? "GlOS wants to change something for the whole computer." : flow?.message ?? ""

    PanelWindow {
        visible: agent.isActive && Desk.asked !== null
        screen: Desk.asked
        color: "transparent"
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "glos-ask"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        onVisibleChanged: { word.text = ""; if (visible) word.input.forceActiveFocus(); }

        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 16 / 255, 40 / 255, 0.38) }
        MouseArea { anchors.fill: parent }
        Rectangle {
            id: sheet
            anchors.centerIn: parent
            width: 378; height: inside.height + 40
            radius: 22
            color: Tone.night ? (Look.black || Tone.clear ? "#1a1e25" : "#0f2239") : "#f6fbfe"
            border { width: 1; color: Qt.rgba(1, 1, 1, Tone.night ? 0.16 : 0.9) }
            Column {
                id: inside
                x: 24; y: 20
                width: parent.width - 48
                spacing: 12
                Row {
                    spacing: 14
                    Image { source: "icons/set-shield.png"; width: 48; height: 45; sourceSize: Qt.size(128, 120) }
                    Column {
                        width: inside.width - 62
                        spacing: 2
                        PageText { width: parent.width; size: 16; strong: true; text: "Type your password" }
                        PageText { width: parent.width; faint: true; text: ask.what }
                    }
                }
                Field {
                    id: word
                    width: parent.width; height: 36
                    onPage: true
                    path: Icons.lock
                    secret: !(ask.flow?.responseVisible ?? false)
                    hint: "Password"
                    onAccepted: go.used()
                    onEscaped: ask.flow?.cancelAuthenticationRequest()
                }
                PageText {
                    width: parent.width
                    visible: text !== ""
                    color: Tone.wrong
                    text: ask.flow?.failed ? "That was not the right password. Try again." : ask.flow?.supplementaryIsError ? ask.flow.supplementaryMessage : ""
                }
                Row {
                    anchors.right: parent.right
                    spacing: 8
                    PageButton { height: 32; name: "Cancel"; onUsed: ask.flow?.cancelAuthenticationRequest() }
                    PageButton { id: go; height: 32; blue: true; name: "Continue"; enabled: word.text !== "" && (ask.flow?.isResponseRequired ?? false); onUsed: if (enabled) { ask.flow.submit(word.text); word.text = ""; } }
                }
            }
        }
    }
}
