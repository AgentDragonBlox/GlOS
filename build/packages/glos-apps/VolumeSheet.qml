import GlOS
import QtQuick
import QtQuick.Effects

// How large a volume is: a new one, or one that is there. The tube is the room there is, and its edge can be pulled.
FocusScope {
    id: sheet
    property bool open: false
    property var one: null // the volume that changes, or that gives room to the new one; null when free room becomes a volume
    property bool fresh: false // a new one
    property real from: 0 // where the free room begins
    property real all: 0 // bytes in the whole tube
    property real least: 0
    property real most: 0
    property real size: 0
    property string wrong
    property bool sent: false // what runs was asked from here
    readonly property bool busy: sent && Computer.changing !== ""
    readonly property real step: 1e9
    signal asked
    signal finished(string letter, bool fresh)
    property var was: null
    property var tell: n => ""

    function make(from: var, room: real): void { // from: a volume, or the byte where free room begins
        fresh = true;
        one = typeof from === "object" ? from : null;
        sheet.from = one ? 0 : from;
        all = one ? one.most : room;
        least = 5e9; most = one ? one.most - one.least : room;
        name.text = "";
        show(one ? Math.min(most, Math.max(least, Math.round(most / 2 / step) * step)) : most); // free room: all of it
    }
    function change(volume: var): void {
        fresh = false; one = volume;
        all = volume.most; least = volume.least; most = volume.most;
        show(volume.size);
    }
    function show(n: real): void {
        if (!open) was = Window.activeFocusItem;
        size = n; wrong = ""; sent = false; open = true;
        if (fresh) name.input.forceActiveFocus(); else tube.forceActiveFocus();
        asked();
    }
    function close(): void { open = false; was?.forceActiveFocus() }
    function set(n: real): void { size = n >= most - step / 2 ? most : Math.max(least, Math.round(n / step) * step) } // whole gigabytes, or all of it
    function go(): void {
        if (busy || !ok) return;
        wrong = ""; sent = true;
        const n = Math.round(size).toString();
        Computer.change(fresh ? ["make", Computer.layout.mark, one ? "C" : Math.round(from).toString(), n, name.text.trim()] : ["size", Computer.layout.mark, one.letter, n]);
    }
    readonly property bool ok: fresh || Math.abs(size - (one?.size ?? 0)) > 5e7
    Connections {
        target: Computer
        enabled: sheet.sent
        function onChanged(letter, problem) { sheet.sent = false; if (problem) sheet.wrong = problem; else if (letter) { if (sheet.open) sheet.close(); sheet.finished(letter, sheet.fresh); } }
    }

    anchors.fill: parent
    visible: open
    z: 21
    Keys.onEscapePressed: close()
    Keys.onReturnPressed: go()
    Keys.onEnterPressed: go()
    Rectangle { anchors.fill: parent; radius: 22; color: Qt.rgba(0, 16 / 255, 40 / 255, 0.34) }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: wheel => wheel.accepted = true }
    RectangularShadow { anchors.fill: plate; offset.y: 14; radius: 20; blur: 40; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.4) }
    Rectangle {
        id: plate
        anchors.centerIn: parent
        width: Math.min(480, parent.width - 40); height: inside.height + 40
        radius: 20
        color: Tone.night ? (Look.black || Tone.clear ? "#1a1e25" : "#0f2239") : "#f6fbfe"
        border { width: 1; color: Qt.rgba(1, 1, 1, Tone.night ? 0.16 : 0.9) }
        Column {
            id: inside
            x: 24; y: 20
            width: parent.width - 48
            spacing: 12
            PageText { width: parent.width; size: 16; strong: true; text: sheet.fresh ? "New volume" : "Size of " + (sheet.one?.name ?? "") }
            Field { id: name; visible: sheet.fresh; enabled: !sheet.busy; width: parent.width; height: 34; onPage: true; path: ""; hint: "Name"; input.maximumLength: 24; onAccepted: sheet.go(); onEscaped: sheet.close() }

            // From the left: what is used, what could still be given away, and the other side of the edge.
            MouseArea {
                id: tube
                readonly property real edge: sheet.all > 0 ? (sheet.fresh ? 1 - sheet.size / sheet.all : sheet.size / sheet.all) : 1
                readonly property real used: sheet.one && sheet.all > 0 ? sheet.one.used / sheet.all : 0
                readonly property bool green: sheet.fresh // the right side becomes something
                width: parent.width; height: 40
                enabled: !sheet.busy
                preventStealing: true
                activeFocusOnTab: true
                hoverEnabled: true
                cursorShape: Qt.SizeHorCursor
                Accessible.role: Accessible.Slider
                Accessible.name: "Size"
                function pull(x: real): void { const n = Math.max(0, Math.min(1, x / width)) * sheet.all; sheet.set(sheet.fresh ? sheet.all - n : n) }
                onPressed: mouse => { forceActiveFocus(); pull(mouse.x) }
                onPositionChanged: mouse => { if (pressed) pull(mouse.x) }
                onWheel: wheel => { const n = Roll.level(wheel); if (n) sheet.set(sheet.size + n * sheet.step) }
                Keys.onLeftPressed: sheet.set(sheet.size + (sheet.fresh ? 1 : -1) * sheet.step)
                Keys.onRightPressed: sheet.set(sheet.size - (sheet.fresh ? 1 : -1) * sheet.step)
                Slab { id: well; y: 5; width: parent.width; height: 30; high: Tone.night ? "#0a1a2f" : "#cfe2ef"; base: Tone.night ? "#1c3350" : "#eef7fc"; dent: Qt.vector3d(1, 3, 0.32) }
                component Part: Item {
                    property color high
                    property color upper
                    property color lower
                    property color base
                    y: 5; height: 30
                    clip: true
                    Slab { x: -parent.x; width: tube.width; height: 30; glossy: true; high: parent.high; upper: parent.upper; lower: parent.lower; base: parent.base }
                }
                Part { width: sheet.one ? tube.width * tube.edge : 0; high: "#c4e8ff"; upper: "#8cc8f5"; lower: "#6db2ea"; base: "#a4d8fb" }
                Part { width: tube.width * tube.used; high: "#8fd3ff"; upper: "#3b9cec"; lower: "#1a78d2"; base: "#4fb4f6" }
                Part { visible: tube.green; x: tube.width * tube.edge; width: tube.width - x; high: "#8ff0cf"; upper: "#2fc79c"; lower: "#12a47c"; base: "#46dcb0" }
                Rectangle {
                    y: 6; x: 1; width: parent.width - 2; height: 28; radius: 14
                    gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.5) } GradientStop { position: 0.4; color: Qt.rgba(1, 1, 1, 0.1) } GradientStop { position: 0.41; color: Qt.rgba(1, 1, 1, 0) } }
                }
                Item { // while it works, a light passes through
                    visible: sheet.busy
                    y: 5; width: parent.width; height: 30
                    clip: true
                    Rectangle {
                        width: 120; height: parent.height
                        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0) } GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.5) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) } }
                        NumberAnimation on x { running: sheet.busy; loops: Animation.Infinite; from: -120; to: tube.width; duration: 2800; easing.type: Easing.InOutQuad }
                    }
                }
                Slab {
                    visible: !sheet.busy
                    x: Math.max(0, Math.min(tube.width - width, tube.width * tube.edge - width / 2)); y: 0
                    width: 18; height: 40; radius: 9
                    glossy: true
                    high: "white"; upper: "#e2f3ff"; lower: "#c5e6fb"; base: "white"
                    lit: Qt.vector3d(1, 0, 1)
                    drop: Qt.vector3d(2, 6, tube.activeFocus || tube.containsMouse ? 0.8 : 0.4)
                }
            }
            Item {
                width: parent.width; height: 20
                PageText { size: 14; strong: true; wrapMode: Text.NoWrap; text: sheet.one ? sheet.one.name + ", " + sheet.tell(sheet.fresh ? Math.min(sheet.one.size, sheet.all - sheet.size) : sheet.size) : sheet.all - sheet.size > 5e8 ? "Free, " + sheet.tell(sheet.all - sheet.size) : "" }
                PageText { anchors.right: parent.right; size: 14; strong: true; wrapMode: Text.NoWrap; text: sheet.fresh ? (name.text.trim() || "New volume") + ", " + sheet.tell(sheet.size) : sheet.all - sheet.size > 5e7 ? "Free, " + sheet.tell(sheet.all - sheet.size) : "" }
            }
            PageText {
                width: parent.width
                visible: text !== ""
                faint: sheet.wrong === ""; color: sheet.wrong ? Tone.wrong : Tone.faint
                text: sheet.wrong || (!sheet.busy ? "" : Computer.changing === "shrink" ? "Moving files together. This can take a few minutes, and you can keep using the computer." : Computer.changing === "ask" ? "Waiting for your password." : "Almost there.")
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                PageButton { height: 32; name: sheet.busy ? "Hide" : "Cancel"; onUsed: sheet.close() }
                PageButton { height: 32; blue: true; visible: !sheet.busy; enabled: sheet.ok; name: sheet.fresh ? "Make volume" : "Change size"; onUsed: sheet.go() }
            }
        }
    }
}
