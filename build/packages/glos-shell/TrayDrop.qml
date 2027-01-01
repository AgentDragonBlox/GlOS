import GlOS
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets

// Apps that go on in the background, such as a chat or a game store: a drop of glass beside the right bar with their
// pictures in it. A click draws it out into a strip. Without such apps there is no drop.
PanelWindow {
    id: panel

    readonly property var apps: Desk.behind
    readonly property bool alone: apps.length === 1 // then the drop is that app
    readonly property bool calls: apps.some(a => a.status === Status.NeedsAttention)
    property bool wide: false
    readonly property bool asked: Desk.open === "tray" && Desk.card?.kind === "app"
    onAppsChanged: if (apps.length < 2) wide = false
    Connections { target: Desk; function onDownChanged() { if (Desk.down) panel.wide = false } }

    // As far as the gap between the bars goes. What does not fit can be scrolled to.
    readonly property int step: 42
    readonly property int room: Math.floor(((screen?.width ?? 1440) - 24 - Windows.barWide - 12 - 279 - Desk.cell - (Fold.handy ? 33 : 0) - (Boards.second ? 33 : 0)) / 3) * 3
    readonly property int full: Math.max(60, Math.min(room, Math.ceil((apps.length * step + 18) / 3) * 3))
    readonly property rect bar: Qt.rect(21, 22, wide ? full : 60, 60)

    visible: Desk.there && apps.length > 0
    screen: Desk.here
    anchors { right: true; bottom: true }
    margins.right: 264 + Desk.cell + (Fold.handy ? 33 : 0) + (Boards.second ? 33 : 0)
    margins.bottom: Desk.down ? -implicitHeight : 0
    implicitWidth: bar.width + 36
    implicitHeight: 102
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: Desk.layer
    WlrLayershell.namespace: "glos-drop"
    color: "transparent"
    Component.onCompleted: Desk.bars.push(panel)
    mask: Region { x: panel.bar.x; y: panel.bar.y; width: panel.bar.width; height: panel.bar.height; radius: 30; Region { x: panel.bar.x + 12; y: panel.bar.y + 30; width: panel.bar.width - 24; height: 50 } }

    // Left alone, the strip runs together again.
    Timer { running: panel.wide && !over.hovered && !panel.asked; interval: 1600; onTriggered: panel.wide = false }

    BarGlass {
        anchors.fill: parent
        box: Qt.vector4d(panel.bar.x, panel.bar.y, panel.bar.width, panel.bar.height)
        radius: 30
        tint: Qt.vector4d(Desk.barTint.r, Desk.barTint.g, Desk.barTint.b, Desk.barTint.a)
    }

    // An icon as its app sends it. One that names a picture nobody has gets that of the app itself, or else a drop.
    component Face: Item {
        id: face
        property var app
        property real size
        // Some send no picture along while they call for attention: then the one from before stays.
        property string last: ""
        readonly property string sent: { const s = app?.icon ?? ""; if (s.startsWith("image://qspixmap") && app.status === Status.NeedsAttention) return ""; const n = /^image:\/\/icon\/([^?]*)$/.exec(s)?.[1]; return n === undefined || n.startsWith("/") || n && Quickshell.hasThemeIcon(n) ? s : "" }
        onSentChanged: if (sent) last = sent
        onAppChanged: last = sent
        Component.onCompleted: last = sent
        readonly property string shown: sent || last
        readonly property bool known: shown !== ""
        readonly property var entry: !app || known ? null : DesktopEntries.heuristicLookup(app.id)
        width: size; height: size
        IconImage { visible: face.known; anchors.fill: parent; source: face.shown; asynchronous: true; mipmap: true }
        AppPicture { visible: face.entry !== null; anchors.fill: parent; size: face.size; app: face.entry ? Apps.of(face.entry.id) : null }
        Glyph { visible: !face.known && face.entry === null; size: face.size; thick: 2; path: Icons.drop }
    }

    Item {
        id: inner
        x: panel.bar.x; y: panel.bar.y
        width: panel.bar.width; height: panel.bar.height
        HoverHandler { id: over }
        function from(x: real): real { return panel.margins.right + 15 + width - x } // from the right side of the screen
        function tell(app: var, x: real): void { Desk.tip = { at: (panel.screen?.width ?? 1440) - from(x), name: app ? Desk.nameOf(app) : panel.apps.map(a => Desk.nameOf(a)).slice(0, 4).join(", ") + (panel.apps.length > 4 ? " and more" : ""), app: panel, windows: [] } }
        function use(app: var, x: real): void { Desk.tip = null; if (app.onlyMenu) Desk.ask("app", from(x), app); else { Desk.close(); Desk.opening(app.id ?? ""); app.activate(); panel.wide = false; } }

        Light {
            anchors.fill: parent
            readonly property Item one: panel.wide ? strip.lit : null
            // In the strip the light waits on the app that calls.
            readonly property int caller: panel.apps.findIndex(a => a.status === Status.NeedsAttention)
            readonly property bool idle: panel.wide && !one && !panel.asked
            lit: panel.wide ? !idle || caller >= 0 : drop.containsMouse || panel.asked || beat.on
            at: panel.asked ? inner.width - (Desk.card.from - panel.margins.right - 15) : one ? strip.x + one.x + panel.step / 2 - strip.contentX : idle && caller >= 0 ? strip.x + (caller + 0.5) * panel.step - strip.contentX : 30
            pointer: Qt.vector2d(at, 30)
            hue: caller >= 0 && (idle || !panel.wide || one?.modelData === panel.apps[caller]) ? "#ffd27a" : "#78dcff"
        }
        // One of them wants something: the drop glows slowly until it was looked at.
        Timer { id: beat; property bool on: false; running: panel.calls && !panel.wide; interval: 900; repeat: true; onTriggered: on = !on; onRunningChanged: on = running }

        // The drop: one picture, or the first four like in an app folder.
        Item {
            anchors.fill: parent
            opacity: panel.wide ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Face { visible: panel.alone; anchors.centerIn: parent; size: 26; app: panel.apps[0] ?? null }
            Grid {
                visible: !panel.alone
                anchors.centerIn: parent
                columns: 2; spacing: 4
                Repeater { model: panel.alone ? 0 : Math.min(4, panel.apps.length); Face { required property int index; size: 16; app: panel.apps[index] ?? null } }
            }
        }
        MouseArea {
            id: drop
            enabled: !panel.wide
            visible: enabled
            width: parent.width; height: 80
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            Accessible.role: Accessible.Button
            Accessible.name: panel.alone ? Desk.nameOf(panel.apps[0]) : "Apps in the background"
            property bool finger: false
            onPressed: mouse => finger = mouse.source === Qt.MouseEventSynthesizedByQt
            onContainsMouseChanged: { if (containsMouse) inner.tell(panel.alone ? panel.apps[0] : null, 30); else if (Desk.tip?.app === panel) Desk.tip = null }
            onPressAndHold: mouse => { if (finger && panel.alone) Desk.ask("app", inner.from(30), panel.apps[0]); else mouse.accepted = false }
            onClicked: mouse => {
                Desk.tip = null;
                if (!panel.alone) { Desk.close(); strip.under = 60 - mouse.x; panel.wide = true; opened.restart(); }
                else if (mouse.button === Qt.RightButton) Desk.ask("app", inner.from(30), panel.apps[0]);
                else inner.use(panel.apps[0], 30);
            }
        }

        // The strip.
        Flickable {
            id: strip
            property Item lit: null
            // While the drop is drawn out the pointer stays where it is, and Qt only notices what came under it at the next move.
            property real under: 0
            Timer { id: opened; interval: 140; onTriggered: strip.lit = line.childAt(strip.contentX + panel.bar.width - strip.under - strip.x, 40) }
            x: 9
            width: parent.width - 18; height: 80
            contentWidth: panel.apps.length * panel.step
            boundsBehavior: Flickable.StopAtBounds
            clip: contentWidth > width
            enabled: panel.wide
            opacity: panel.wide ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Row {
                id: line
                Repeater {
                    model: ScriptModel { values: panel.apps }
                    MouseArea {
                        id: one
                        required property var modelData
                        width: panel.step; height: 80
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        Accessible.role: Accessible.Button
                        Accessible.name: Desk.nameOf(modelData)
                        property bool finger: false
                        onPressed: mouse => finger = mouse.source === Qt.MouseEventSynthesizedByQt
                        onContainsMouseChanged: {
                            if (opened.running) return;
                            if (containsMouse) { strip.lit = one; inner.tell(modelData, mapToItem(inner, width / 2, 0).x); }
                            else { if (strip.lit === one) strip.lit = null; if (Desk.tip?.app === panel) Desk.tip = null; }
                        }
                        Component.onDestruction: if (strip.lit === one) strip.lit = null
                        onPressAndHold: mouse => { if (finger) Desk.ask("app", inner.from(mapToItem(inner, width / 2, 0).x), modelData); else mouse.accepted = false }
                        onClicked: mouse => {
                            const x = mapToItem(inner, width / 2, 0).x;
                            if (mouse.button === Qt.RightButton) Desk.ask("app", inner.from(x), modelData);
                            else if (mouse.button === Qt.MiddleButton) modelData.secondaryActivate();
                            else inner.use(modelData, x);
                        }
                        onWheel: wheel => { if (strip.contentWidth > strip.width) strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width, strip.contentX - wheel.angleDelta.y / 2)); else modelData.scroll(wheel.angleDelta.y, false) }
                        Face { x: 9; y: 18; size: 24; app: one.modelData; scale: one.pressed ? 0.92 : 1; Behavior on scale { NumberAnimation { duration: 120 } } }
                    }
                }
            }
        }
    }
}
