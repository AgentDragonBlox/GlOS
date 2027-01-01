import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// The open windows view. The windows in it are the real ones: the desktop draws them somewhere else for a while
// (windows.lua). Here are the frosted sheet behind them, their names, and what the mouse and keys do.
Scope {
    id: view

    readonly property bool flip: Desk.view === "flip"
    readonly property var cards: Desk.cards.map(c => ({ address: c.address, corners: c.corners, plane: c.plane, window: Windows.all.find(w => Windows.address(w) === c.address) ?? null }))
    property int aim: 0
    readonly property var chosen: cards[Math.min(aim, cards.length - 1)] ?? null

    function open(card: var): void { if (card) Desk.leaveView(card.address) }
    function turn(by: int): void { // Flip 3D: the next one comes to the front
        if (!cards.length) return;
        aim = (aim + by + cards.length) % cards.length;
        Desk.tell(`glos_view_lit(${aim + 1})`);
    }
    // The window under a point. In Flip 3D the front one lies on the others.
    function under(x: real, y: real): int {
        const n = cards.length;
        for (let k = 0; k < n; k++) {
            const i = flip ? (aim + k) % n : k, c = cards[i].corners;
            if (c.every((p, j) => { const q = c[(j + 1) % 4]; return (q.x - p.x) * (y - p.y) - (q.y - p.y) * (x - p.x) >= 0; })) return i;
        }
        return -1;
    }
    Connections { target: Desk; function onViewChanged() { view.aim = 0 } }

    PanelWindow {
        visible: Desk.view !== ""
        color: "transparent"
        screen: Desk.here
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "glos-behind"
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.004) }
    }

    PanelWindow {
        id: over
        visible: Desk.view !== ""
        color: "transparent"
        screen: Desk.here
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "glos-view"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        mask: Region { width: over.width; height: over.height - 96 } // the bars and the switch below stay in use
        HyprlandFocusGrab { windows: [over, choice, ...Desk.bars]; active: over.visible; onCleared: Desk.leaveView("") }
        onVisibleChanged: if (visible) board.forceActiveFocus()

        MouseArea {
            id: board
            anchors.fill: parent
            hoverEnabled: true
            focus: true
            property point last: Qt.point(-1, -1)
            property point from
            property var held: null // the window that is dragged to another desktop
            property bool carried: false
            onPositionChanged: mouse => {
                const moved = last.x >= 0 && (Math.abs(mouse.x - last.x) > 1 || Math.abs(mouse.y - last.y) > 1);
                last = Qt.point(mouse.x, mouse.y);
                if (pressed && held && !carried && Math.hypot(mouse.x - from.x, mouse.y - from.y) > 9) carried = true;
                if (view.flip || !moved || pressed) return;
                const i = view.under(mouse.x, mouse.y);
                if (i >= 0) view.aim = i;
            }
            onPressed: mouse => { from = Qt.point(mouse.x, mouse.y); held = !view.flip ? view.cards[view.under(mouse.x, mouse.y)] ?? null : null; carried = false; }
            onReleased: mouse => {
                if (!carried) return;
                const tile = desks.under(mouse.x, mouse.y), window = held?.window;
                held = null;
                if (tile && window) Spaces.go(tile, window, true);
            }
            onCanceled: held = null
            onClicked: mouse => {
                if (carried) return;
                const i = view.under(mouse.x, mouse.y);
                if (i < 0) Desk.leaveView("");
                else if (view.flip && i !== view.aim) view.turn(i - view.aim);
                else view.open(view.cards[i]);
            }
            onWheel: wheel => { const n = Roll.pages(wheel); if (view.flip && n) view.turn(n > 0 ? 1 : -1) }
            Keys.onPressed: event => {
                const n = view.cards.length, step = k => { if (view.flip) view.turn(k); else if (n) view.aim = (view.aim + k + n) % n; };
                const cols = n <= 3 ? n : Math.ceil(n / 2);
                event.accepted = true;
                if (event.key === Qt.Key_Escape) Desk.leaveView("");
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) view.open(view.chosen);
                else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) step(-1);
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) step(1);
                else if (event.key === Qt.Key_Up) view.flip ? step(-1) : view.aim >= cols && (view.aim -= cols);
                else if (event.key === Qt.Key_Down) view.flip ? step(1) : view.aim + cols < n && (view.aim += cols);
                else event.accepted = false;
            }
        }

        // Flip 3D: the ring of light, standing in the room like the front window.
        Item {
            id: ring
            readonly property var v: view.chosen?.plane ?? [0, 0, 1, 1, 0, 0, 0, 1, 0]
            visible: opacity > 0
            opacity: view.flip && view.chosen && !turning.running ? 1 : 0
            Behavior on opacity { enabled: ring.opacity < 1; NumberAnimation { duration: 180 } }
            onVChanged: turning.restart()
            Timer { id: turning; interval: 400 }
            width: 600; height: 600 * Math.hypot(v[7], v[6]) / Math.max(1, Math.hypot(v[3] - over.width / 2 * v[5], v[5] * 1700))
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(ring.v[3] / ring.width, ring.v[6] / ring.height, 0, ring.v[0],
                                     ring.v[4] / ring.width, ring.v[7] / ring.height, 0, ring.v[1],
                                     0, 0, 1, 0,
                                     ring.v[5] / ring.width, ring.v[8] / ring.height, 0, ring.v[2])
            }
            Repeater {
                model: 9
                Rectangle {
                    required property int index
                    anchors { fill: parent; margins: -3 - index * 2 }
                    radius: 24 + index * 2
                    color: "transparent"
                    antialiasing: true
                    border { width: 2.6; color: Qt.rgba(90 / 255, 200 / 255, 1, 0.34 * Math.pow(1 - index / 9, 1.6)) }
                }
            }
            Rectangle { anchors { fill: parent; margins: -2 } radius: 23; color: "transparent"; antialiasing: true; border { width: 2; color: Qt.rgba(1, 1, 1, 0.92) } }
        }

        // Names below the windows, and a ring of light round the chosen one.
        Item {
            id: names
            anchors.fill: parent
            opacity: !view.flip && view.cards.length > 0 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { enabled: names.opacity < 1; SequentialAnimation { PauseAnimation { duration: names.opacity > 0 ? 0 : 260 } NumberAnimation { duration: 180 } } }
            Repeater {
                model: view.flip ? [] : view.cards
                Item {
                    id: card
                    required property var modelData
                    required property int index
                    readonly property bool on: view.aim === index
                    x: modelData.corners[0].x; y: modelData.corners[0].y
                    width: modelData.corners[2].x - x; height: modelData.corners[2].y - y

                    Repeater { // the soft part of the ring, drawn outside the window only
                        model: card.on ? 9 : 0
                        Rectangle {
                            required property int index
                            anchors { fill: parent; margins: -3 - index * 1.5 }
                            radius: 15 + index * 1.5
                            color: "transparent"
                            border { width: 2; color: Qt.rgba(90 / 255, 200 / 255, 1, 0.30 * Math.pow(1 - index / 9, 1.6)) }
                        }
                    }
                    Rectangle { visible: card.on; anchors { fill: parent; margins: -2.5 } radius: 14.5; color: "transparent"; border { width: 2.5; color: "white" } }

                    TipGlass {
                        id: tag
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 11 }
                        width: Math.min(260, title.implicitWidth + 46); height: 30
                        radius: 15
                        high: Look.black ? Qt.rgba(6 / 255, 8 / 255, 12 / 255, 0.55) : Look.blue ? (Look.night ? Qt.rgba(8 / 255, 34 / 255, 72 / 255, 0.5) : Qt.rgba(0, 70 / 255, 168 / 255, 0.56)) : Look.night ? Qt.rgba(8 / 255, 34 / 255, 72 / 255, 0.5) : Qt.rgba(4 / 255, 54 / 255, 112 / 255, 0.56)
                        AppPicture { x: 9; y: 5; size: 20; app: card.modelData.window ? Apps.of(card.modelData.window.appId) : null }
                        Words { id: title; x: 35; width: parent.width - 46; height: 30; size: 13.5; text: card.modelData.window?.title || (card.modelData.window ? Apps.of(card.modelData.window.appId).name : ""); elide: Text.ElideRight }
                    }
                    Press {
                        id: shut
                        visible: card.on
                        x: card.width - 17; y: -13
                        width: 30; height: 30
                        name: "Close " + title.text
                        activeFocusOnTab: false
                        onUsed: card.modelData.window?.close()
                        Slab { anchors.fill: parent; high: shut.lit ? "#d6402f" : Qt.rgba(20 / 255, 34 / 255, 52 / 255, 0.78); lit: Qt.vector3d(1, 0.7, 0.7); ring: Qt.vector2d(0.8, 0.4); drop: Qt.vector3d(2, 8, 0.4) }
                        Glyph { anchors.centerIn: parent; size: 11; thick: 3.4; path: Icons.cross }
                    }
                }
            }
        }

        // Flip 3D names the front window below it, with a way to the next.
        TipGlass {
            id: strip
            visible: view.flip && view.cards.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - 146
            width: Math.max(164, name.width + 20) + 80; height: 42
            radius: 21
            high: tint.high
            QtObject { id: tint; readonly property color high: Look.black ? Qt.rgba(6 / 255, 8 / 255, 12 / 255, 0.55) : Look.blue ? Qt.rgba(0, 70 / 255, 168 / 255, 0.56) : Look.night ? Qt.rgba(8 / 255, 34 / 255, 72 / 255, 0.5) : Qt.rgba(4 / 255, 54 / 255, 112 / 255, 0.56) }
            Repeater {
                model: [{ name: "Previous window", path: Icons.back, by: -1 }, { name: "Next window", path: Icons.next, by: 1 }]
                Press {
                    id: way
                    required property var modelData
                    x: modelData.by < 0 ? 2 : strip.width - 40; y: 2
                    width: 38; height: 38
                    name: modelData.name
                    activeFocusOnTab: false
                    onUsed: view.turn(modelData.by)
                    Rectangle { anchors.fill: parent; radius: 19; color: Qt.rgba(1, 1, 1, way.lit ? 0.2 : 0) }
                    Glyph { anchors.centerIn: parent; size: 18; path: way.modelData.path }
                }
            }
            Row {
                id: name
                anchors.horizontalCenter: parent.horizontalCenter
                height: 42
                spacing: 9
                AppPicture { y: 9; size: 24; app: view.chosen?.window ? Apps.of(view.chosen.window.appId) : null }
                Words { width: Math.min(260, implicitWidth); height: 42; text: view.chosen?.window?.title || (view.chosen?.window ? Apps.of(view.chosen.window.appId).name : ""); elide: Text.ElideRight }
            }
        }

        // The desktops of this screen, as small panes of glass with their windows in them. A window can be dragged onto one.
        Row {
            id: desks
            readonly property var all: Desk.view ? Spaces.on(Desk.here) : []
            readonly property bool more: all.length > 0 && Spaces.windows(all[all.length - 1]).length > 0
            function under(x: real, y: real): string {
                for (let i = 0; i < tiles.count; i++) { const t = tiles.itemAt(i), at = t.mapFromItem(board, x, y); if (at.x >= -5 && at.y >= -14 && at.x < t.width + 5 && at.y < t.height + 14) return t.to; }
                return "";
            }
            visible: opacity > 0
            opacity: !view.flip && all.length > 0 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18
            spacing: 10
            onAllChanged: if (Desk.view) Hyprland.refreshToplevels()
            Repeater {
                id: tiles
                model: desks.all.length + (desks.more ? 1 : 0)
                Press {
                    id: tile
                    required property int index
                    readonly property var space: desks.all[index] ?? null // none: a new one
                    readonly property string to: space ? "id:" + space.id : "new"
                    readonly property bool now: space?.active ?? false
                    readonly property bool aimed: board.carried && board.held && desks.under(board.mouseX, board.mouseY) === to
                    readonly property real part: height / Desk.high
                    activeFocusOnTab: false
                    name: space ? "Desktop " + (index + 1) : "New desktop"
                    width: space ? Math.round(height * Desk.wide / Desk.high) : 52; height: 76
                    scale: aimed ? 1.07 : 1
                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                    onUsed: { if (now) Desk.leaveView(""); else Spaces.go(to, null, false); }
                    TipGlass { anchors.fill: parent; radius: 14; drop: Qt.vector3d(3, 12, 0.28) }
                    Slab { anchors.fill: parent; radius: 14; visible: tile.now || tile.lit || tile.aimed; high: Qt.rgba(1, 1, 1, tile.now ? 0.20 : 0.13) }
                    Repeater {
                        model: tile.space ? Spaces.windows(tile.space) : []
                        Item {
                            id: pane
                            required property var modelData
                            readonly property var ipc: Windows.inHyprland(modelData)?.lastIpcObject ?? null
                            readonly property var at: ipc?.at ?? [0, 0]
                            readonly property var size: ipc?.size ?? [0, 0]
                            visible: size[0] > 0
                            x: Math.max(3, Math.min(tile.width - width - 3, (at[0] - (Desk.here?.x ?? 0)) * tile.part)); y: Math.max(3, Math.min(tile.height - height - 3, (at[1] - (Desk.here?.y ?? 0)) * tile.part))
                            width: Math.min(tile.width - 6, Math.max(20, size[0] * tile.part)); height: Math.min(tile.height - 6, Math.max(18, size[1] * tile.part))
                            Slab { anchors.fill: parent; radius: 5; high: Qt.rgba(1, 1, 1, 0.34); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.4) }
                            AppPicture { anchors.centerIn: parent; size: Math.min(24, pane.height - 2); app: Apps.of(pane.modelData.appId) }
                        }
                    }
                    Rectangle { visible: tile.now || tile.aimed; anchors { fill: parent; margins: -2 } radius: 16; color: "transparent"; border { width: 2; color: "white" } }
                    Glyph { visible: !tile.space; anchors.centerIn: parent; size: 18; thick: 2.4; path: "M12 5v14M5 12h14" }
                    Words { visible: tile.space && Spaces.windows(tile.space).length === 0; anchors.fill: parent; align: Text.AlignHCenter; size: 16; weight: Font.DemiBold; text: String(tile.index + 1) }
                }
            }
        }
        TipGlass { // the window on its way to another desktop
            visible: board.carried && board.held
            x: board.mouseX - 24; y: board.mouseY - 24
            width: 48; height: 48; radius: 16
            AppPicture { anchors.centerIn: parent; size: 32; app: board.held?.window ? Apps.of(board.held.window.appId) : null }
        }

        Item {
            visible: Desk.view !== "" && view.cards.length === 0 && !Windows.all.some(w => Windows.isAway(w) || Spaces.shown(w))
            anchors.horizontalCenter: parent.horizontalCenter
            y: 306
            width: 380; height: 112
            Sheet { anchors.fill: parent }
            Words { y: 24; width: 380; height: 28; align: Text.AlignHCenter; size: 18; weight: Font.DemiBold; text: desks.all.length > 1 ? "This desktop is empty" : "No windows are open" }
            Words { y: 58; width: 380; height: 22; align: Text.AlignHCenter; size: 14; weight: Font.Normal; text: "Open an app from the taskbar or the start menu." }
        }
    }

    // Side by side or Flip 3D, in the gap between the bars.
    PanelWindow {
        id: choice
        readonly property real barEnd: 24 + Windows.barWide
        visible: Desk.view !== ""
        color: "transparent"
        screen: Desk.here
        anchors { left: true; bottom: true }
        margins.left: Math.round(((barEnd + Desk.wide - Desk.trayWide) / 2 - 126) / 3) * 3 - 24
        implicitWidth: 300; implicitHeight: 102
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "glos-view-switch"
        mask: Region { x: 24; y: 22; width: 252; height: 60; radius: 30 }
        BarGlass { anchors.fill: parent; box: Qt.vector4d(24, 22, 252, 60); radius: 30 }
        Repeater {
            model: [{ name: "Side by side", way: "flat", path: Icons.grid }, { name: "Flip 3D", way: "flip", path: Icons.flip }]
            Press {
                id: half
                required property var modelData
                required property int index
                readonly property bool on: Desk.view === modelData.way
                x: 31 + 120 * index; y: 29
                width: 118; height: 46
                name: modelData.name
                onUsed: if (!on) Desk.showWindows(modelData.way)
                Slab {
                    anchors.fill: parent
                    visible: half.on || half.lit
                    glossy: half.on && !Look.black
                    high: !half.on ? Qt.rgba(1, 1, 1, 0.12) : Look.black ? Qt.rgba(1, 1, 1, 0.2) : "#2a86d8"
                    upper: half.on && !Look.black ? "#1470c4" : high; lower: half.on && !Look.black ? "#0a5fb0" : high; base: half.on && !Look.black ? "#1a78ca" : high
                    lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.25)
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: 46; spacing: 7
                    Glyph { y: 15; size: 16; thick: 2.4; path: half.modelData.path }
                    Words { width: implicitWidth; height: 46; size: 13.5; weight: Font.DemiBold; text: half.name }
                }
            }
        }
    }
}
