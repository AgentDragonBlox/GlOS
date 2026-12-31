import GlOS
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// The disk was opened with the recovery key, so the password is forgotten. Here is a new one, without knowing the old.
Scope {
    id: again
    property bool open: false
    Process { running: true; command: ["sh", "-c", "grep -qx recovery /run/glos/opened 2>/dev/null && id -nG | grep -qw wheel"]; onExited: code => again.open = code === 0 }
    Process {
        id: change
        property string word: ""
        command: ["sudo", "-n", "/usr/lib/glos/glos-lock", "renew"]
        stdinEnabled: true
        onStarted: { write(word + "\n"); word = ""; }
        onExited: code => { if (code === 0) again.open = false; else sheet.wrong = "That did not work. Your recovery key still opens the disk."; }
    }
    PanelWindow {
        visible: again.open && Desk.home !== null
        screen: Desk.home
        color: "transparent"
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "glos-ask"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        onVisibleChanged: if (visible) one.input.forceActiveFocus()

        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 16 / 255, 40 / 255, 0.38) }
        MouseArea { anchors.fill: parent }
        Rectangle {
            id: sheet
            property string wrong: ""
            anchors.centerIn: parent
            width: 400; height: inside.height + 40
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
                        PageText { width: parent.width; size: 16; strong: true; text: "Choose a new password" }
                        PageText { width: parent.width; faint: true; text: "You opened the disk with your recovery key." }
                    }
                }
                Field { id: one; width: parent.width; height: 36; onPage: true; path: Icons.lock; secret: true; hint: "New password"; onAccepted: two.input.forceActiveFocus() }
                Field { id: two; width: parent.width; height: 36; onPage: true; path: Icons.lock; secret: true; hint: "The same one again"; onAccepted: go.used() }
                PageText { width: parent.width; visible: text !== ""; faint: sheet.wrong === ""; color: sheet.wrong ? Tone.wrong : Tone.faint; text: sheet.wrong || (one.text && one.text.length < 8 ? "Use at least 8 letters or numbers." : two.text && one.text !== two.text ? "These are not the same yet." : "") }
                Row {
                    anchors.right: parent.right
                    spacing: 8
                    PageButton { height: 32; name: "Later"; enabled: !change.running; onUsed: again.open = false }
                    PageButton { id: go; height: 32; blue: true; name: change.running ? "Saving\u2026" : "Save"; enabled: !change.running && one.text.length >= 8 && one.text === two.text; onUsed: if (enabled) { sheet.wrong = ""; change.word = one.text; change.running = true; } }
                }
            }
        }
    }
}
