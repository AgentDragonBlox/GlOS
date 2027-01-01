import GlOS
import QtQuick
import QtQuick.Effects

// What is in a packed file, before anything is taken out of it. Folders open here, and a double click shows one file by itself.
FocusScope {
    id: sheet
    property bool open: false
    property string file
    property string at // the folder inside it
    property var chosen: [] // paths inside
    property int first: -1
    property var was: null
    property var tell: n => ""
    readonly property var rows: pack.how === "ready" ? pack.inside(at) : []
    signal asked
    signal wanted(var names) // to be unpacked: all of it when there are none
    signal showed(string file)
    signal said(string problem)

    function show(path: string): void {
        if (!open) was = Window.activeFocusItem;
        file = path; at = ""; chosen = []; first = -1; open = true; fresh = true;
        pack.open(path);
        list.forceActiveFocus();
        asked();
    }
    function close(): void { open = false; pack.shut(); was?.forceActiveFocus() }
    function enter(folder: string): void { at = folder; chosen = []; first = -1; list.currentIndex = 0; list.positionViewAtBeginning(); }
    function use(row: var): void { if (!row) return; if (row.folder) enter(row.path); else if (row.real) pack.view(row.real); }
    function pick(n: int, more: bool, range: bool): void {
        const path = rows[n].path;
        if (range && first >= 0) chosen = rows.slice(Math.min(first, n), Math.max(first, n) + 1).map(r => r.path);
        else { chosen = !more ? [path] : chosen.includes(path) ? chosen.filter(p => p !== path) : [...chosen, path]; first = n; }
        list.currentIndex = n;
    }
    function go(): void { if (pack.how !== "ready") return; wanted(chosen); close(); }

    property bool fresh: false
    // Often everything lies in one folder. Then that one is open already.
    Pack { id: pack; onChanged: if (how === "ready" && sheet.fresh) { sheet.fresh = false; for (let top = inside(""); top.length === 1 && top[0].folder && sheet.at.length < 200; top = inside(sheet.at)) sheet.at = top[0].path; } onViewed: (file, problem) => problem ? sheet.said(problem) : sheet.showed(file) }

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
        width: Math.min(540, parent.width - 40); height: Math.min(440, parent.height - 32)
        radius: 20
        color: Tone.night ? (Look.black || Tone.clear ? "#1a1e25" : "#0f2239") : "#f6fbfe"
        border { width: 1; color: Qt.rgba(1, 1, 1, Tone.night ? 0.16 : 0.9) }

        FileArt { id: face; visible: sheet.at === ""; x: 20; y: 14; width: 42; height: 42; picture: "file-zip" }
        BackButton { visible: sheet.at !== ""; x: 22; y: 18; onUsed: sheet.enter(sheet.at.split("/").slice(0, -1).join("/")) }
        PageText { x: 74; y: 16; width: parent.width - x - 22; size: 16; strong: true; wrapMode: Text.NoWrap; elide: Text.ElideMiddle; text: (sheet.at || sheet.file).split("/").pop() }
        PageText {
            readonly property int files: sheet.rows.reduce((n, r) => n + (r.folder ? r.things : 1), 0)
            readonly property real bytes: sheet.rows.reduce((n, r) => n < 0 || r.bytes < 0 ? -1 : n + r.bytes, 0)
            x: 74; y: 37; width: parent.width - x - 22
            faint: true; wrapMode: Text.NoWrap; elide: Text.ElideMiddle
            text: pack.how !== "ready" ? "" : (sheet.at !== "" ? "In " + [sheet.file.split("/").pop(), ...sheet.at.split("/").slice(0, -1)].join(", ") + ": " : "") + (files === 1 ? "1 file" : files.toLocaleString(Qt.locale(), "f", 0) + " files") + (bytes >= 0 ? ", " + sheet.tell(bytes) : "")
        }
        Rectangle {
            id: well
            anchors { fill: parent; leftMargin: 20; rightMargin: 20; topMargin: 68; bottomMargin: 62 }
            radius: 12
            color: Tone.night ? Qt.rgba(1, 1, 1, 0.05) : "white"
            border { width: 1; color: Tone.line }
            ListView {
                id: list
                anchors { fill: parent; margins: 5 }
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                acceptedButtons: Qt.NoButton
                model: sheet.rows
                activeFocusOnTab: true
                keyNavigationEnabled: false
                highlightFollowsCurrentItem: false
                function step(n: int, range: bool): void { const to = Math.max(0, Math.min(count - 1, currentIndex + n)); if (count) { sheet.pick(to, false, range); positionViewAtIndex(to, ListView.Contain); } }
                Keys.onPressed: event => {
                    event.accepted = true;
                    const range = !!(event.modifiers & Qt.ShiftModifier);
                    if (event.key === Qt.Key_Down) step(sheet.chosen.length ? 1 : 0, range);
                    else if (event.key === Qt.Key_Up) step(-1, range);
                    else if (event.key === Qt.Key_PageDown) step(8, range);
                    else if (event.key === Qt.Key_PageUp) step(-8, range);
                    else if (event.key === Qt.Key_A && event.modifiers & Qt.ControlModifier) sheet.chosen = sheet.rows.map(r => r.path);
                    else if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Left) { if (sheet.at) sheet.enter(sheet.at.split("/").slice(0, -1).join("/")); }
                    else if (event.key === Qt.Key_Space || event.key === Qt.Key_Right) { if (sheet.chosen.length === 1) sheet.use(sheet.rows[currentIndex]); }
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) sheet.chosen.length === 1 ? sheet.use(sheet.rows[currentIndex]) : sheet.go();
                    else event.accepted = false;
                }
                delegate: MouseArea {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool picked: sheet.chosen.includes(modelData.path)
                    width: list.width; height: 30
                    hoverEnabled: true
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.name
                    onPressed: mouse => { list.forceActiveFocus(); sheet.pick(index, !!(mouse.modifiers & Qt.ControlModifier), !!(mouse.modifiers & Qt.ShiftModifier)) }
                    onDoubleClicked: sheet.use(modelData)
                    Rectangle { anchors.fill: parent; radius: 8; color: row.picked ? (Tone.night ? Qt.rgba(0.35, 0.68, 1, 0.34) : "#cfe9fb") : row.containsMouse ? (Tone.night ? Qt.rgba(1, 1, 1, 0.07) : "#eef7fd") : "transparent" }
                    FileArt { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; picture: row.modelData.picture }
                    PageText { x: 40; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - size.width - 24; wrapMode: Text.NoWrap; elide: Text.ElideMiddle; text: row.modelData.name }
                    PageText { id: size; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } faint: true; wrapMode: Text.NoWrap; text: row.modelData.bytes < 0 ? "" : sheet.tell(row.modelData.bytes) }
                }
            }
            ScrollMark { view: list }
            PageText { visible: pack.how === "bad"; anchors.centerIn: parent; faint: true; text: "It cannot be opened. It may be damaged." }
            PageText { visible: pack.how === "reading" && slow.done; anchors.centerIn: parent; faint: true; text: "Looking inside\u2026" }
            Timer { id: slow; property bool done: false; running: pack.how === "reading"; interval: 300; onTriggered: done = true; onRunningChanged: if (running) done = false }
        }
        Row {
            anchors { right: parent.right; rightMargin: 20; bottom: parent.bottom; bottomMargin: 16 }
            spacing: 8
            PageButton { height: 32; name: "Close"; onUsed: sheet.close() }
            PageButton { height: 32; blue: true; enabled: pack.how === "ready"; name: !sheet.chosen.length ? "Unpack all" : sheet.chosen.length === 1 ? "Unpack this" : "Unpack these " + sheet.chosen.length; onUsed: sheet.go() }
        }
    }
}
