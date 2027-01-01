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
    // The person's own password is tried without Enter once all of it is typed, as at the lock (Welcome.qml, Quick.qml).
    readonly property bool own: flow?.selectedIdentity?.string === Machine.login
    property int long: 0 // how long the password is that is being tried
    property string tried: "" // it went off without Enter
    property bool again: false // Enter was pressed meanwhile
    property bool silent: false // somebody was still typing, so nothing was wrong
    function send(): void { if (!waits || word.text === "") return; silent = false; long = word.text.length; flow.submit(word.text); }
    onFlowChanged: { tried = ""; again = silent = false; long = 0; }
    Connections {
        target: ask.flow
        function onAuthenticationSucceeded() { if (ask.own && ask.long > 0) Quick.learn(ask.long) }
        function onAuthenticationFailed() {
            ask.silent = ask.tried !== "" && word.text !== ask.tried;
            if (ask.tried !== "") Quick.miss();
            ask.tried = "";
            if (!ask.silent) { ask.again = false; word.text = ""; Sounds.play("no"); }
        }
    }
    Timer { id: pause; interval: 120; onTriggered: if (ask.own && ask.waits && ask.tried === "" && word.text.length === Quick.length) { ask.tried = word.text; ask.send(); } }
    // Somebody without a password is never really asked, so then it stays silent.
    readonly property bool waits: agent.isActive && (flow?.isResponseRequired ?? false)
    property bool asked: false
    onWaitsChanged: if (waits && !asked) { asked = true; Sounds.play("ask"); } else if (waits && again) { again = false; go.used(); }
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
                    property int had: 0
                    onTextChanged: { if (text.length > had && text.length === Quick.length) pause.restart(); else pause.stop(); had = text.length; }
                    onAccepted: if (ask.tried !== "") ask.again = true; else go.used()
                    onEscaped: ask.flow?.cancelAuthenticationRequest()
                }
                PageText {
                    width: parent.width
                    visible: text !== ""
                    color: Tone.wrong
                    text: ask.flow?.failed && !ask.silent ? "That was not the right password. Try again." : ask.flow?.supplementaryIsError ? ask.flow.supplementaryMessage : ""
                }
                Row {
                    anchors.right: parent.right
                    spacing: 8
                    PageButton { height: 32; name: "Cancel"; onUsed: ask.flow?.cancelAuthenticationRequest() }
                    PageButton { id: go; height: 32; blue: true; name: "Continue"; enabled: word.text !== "" && (ask.flow?.isResponseRequired ?? false); onUsed: if (enabled) { ask.send(); word.text = ""; } }
                }
            }
        }
    }
}
