import GlOS
import QtQuick
import QtQuick.Effects

// Asks for the password of a locked drive: BitLocker of Windows, or the lock of another Linux.
FocusScope {
    id: sheet
    property bool open: false
    property string device
    property string letter // a volume of ours, from a GlOS that was here before
    property string name
    property bool wrong: false
    property bool busy: false
    signal asked
    property var was: null
    function ask(device: string, name: string, wrong: bool): void {
        if (!open) was = Window.activeFocusItem;
        sheet.device = device; sheet.name = name; sheet.letter = ""; sheet.wrong = wrong; busy = false; open = true;
        word.text = ""; word.input.forceActiveFocus();
        asked();
    }
    function askVolume(letter: string, name: string): void { ask("", name, false); sheet.letter = letter }
    Connections {
        target: Computer
        enabled: sheet.open && sheet.letter !== ""
        function onChanged(letter, problem) { if (letter) sheet.close(); else { sheet.busy = false; sheet.wrong = problem !== ""; word.input.forceActiveFocus(); } }
    }
    function close(): void { open = false; word.text = ""; was?.forceActiveFocus() }
    function go(): void { if (busy || !word.text) return; busy = true; wrong = false; if (letter) Computer.change(["unlock", Computer.layout.mark, letter], word.text); else Computer.connectDisk(device, word.text) }

    anchors.fill: parent
    visible: open
    z: 21
    Keys.onEscapePressed: close()
    Rectangle { anchors.fill: parent; radius: 22; color: Qt.rgba(0, 16 / 255, 40 / 255, 0.34) }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: wheel => wheel.accepted = true }
    RectangularShadow { anchors.fill: plate; offset.y: 14; radius: 20; blur: 40; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.4) }
    Rectangle {
        id: plate
        anchors.centerIn: parent
        width: Math.min(400, parent.width - 40); height: inside.height + 40
        radius: 20
        color: Tone.night ? (Look.black || Tone.clear ? "#1a1e25" : "#0f2239") : "#f6fbfe"
        border { width: 1; color: Qt.rgba(1, 1, 1, Tone.night ? 0.16 : 0.9) }
        Column {
            id: inside
            x: 24; y: 20
            width: parent.width - 48
            spacing: 12
            PageText { width: parent.width; size: 16; strong: true; text: sheet.name + " is locked" }
            Field { id: word; enabled: !sheet.busy; width: parent.width; height: 34; onPage: true; path: ""; hint: "Password or recovery key"; secret: true; onTextChanged: if (/^\d{6}(-?\d{6}){7}$/.test(text)) Qt.callLater(sheet.go); onAccepted: sheet.go(); onEscaped: sheet.close() } // a recovery key always has 48 digits
            PageText { visible: sheet.wrong; width: parent.width; color: Tone.wrong; text: "That is not the right one." }
            Row {
                anchors.right: parent.right
                spacing: 8
                PageButton { height: 32; name: "Cancel"; onUsed: sheet.close() }
                PageButton { height: 32; blue: true; enabled: !sheet.busy && word.text !== ""; name: sheet.busy ? "Opening…" : "Open"; onUsed: sheet.go() }
            }
        }
    }
}
