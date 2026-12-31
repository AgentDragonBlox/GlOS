import GlOS
import QtQuick
import QtQuick.Effects

// Who somebody is on another computer that shares its folders with some people only.
FocusScope {
    id: sheet
    property bool open: false
    property string name
    property bool wrong: false
    signal asked
    signal answered(user: string, password: string)
    signal refused
    property var was: null
    function ask(name: string, wrong: bool): void {
        if (!open) was = Window.activeFocusItem;
        sheet.name = name; sheet.wrong = wrong; open = true;
        word.text = "";
        (who.text ? word : who).input.forceActiveFocus();
        asked();
    }
    function close(): void { open = false; word.text = ""; was?.forceActiveFocus() }
    function leave(): void { close(); refused() }
    function go(): void { if (!who.text.trim()) { who.input.forceActiveFocus(); return; } const a = who.text.trim(), b = word.text; close(); answered(a, b); }

    anchors.fill: parent
    visible: open
    z: 21
    Keys.onEscapePressed: leave()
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
            PageText { width: parent.width; size: 16; strong: true; text: "Who are you on \u201c" + sheet.name + "\u201d?" }
            Field { id: who; width: parent.width; height: 34; onPage: true; path: ""; hint: "Name on that computer"; onAccepted: word.input.forceActiveFocus(); onEscaped: sheet.leave() }
            Field { id: word; width: parent.width; height: 34; onPage: true; path: ""; hint: "Password"; secret: true; onAccepted: sheet.go(); onEscaped: sheet.leave() }
            PageText { visible: sheet.wrong; width: parent.width; color: Tone.wrong; text: "That name or password is not right." }
            Row {
                anchors.right: parent.right
                spacing: 8
                PageButton { height: 32; name: "Cancel"; onUsed: sheet.leave() }
                PageButton { height: 32; blue: true; name: "Open"; onUsed: sheet.go() }
            }
        }
    }
}
