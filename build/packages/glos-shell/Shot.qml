import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

// A picture of the screen. The Print key covers everything with frost. What the pointer is on stays clear: a window,
// or the whole screen beside them. A click takes that, and drawing a square takes just that piece.
PanelWindow {
    id: shot

    property bool drawing: false
    property bool taken: false
    property point from
    property rect spot: Qt.rect(0, 0, 0, 0) // what is clear
    property real round: 0
    readonly property rect all: Qt.rect(0, 0, width, height)

    screen: Desk.eye
    visible: Desk.shooting
    onVisibleChanged: if (visible) { taken = drawing = false; spot = Qt.rect(0, 0, 0, 0); board.forceActiveFocus() }
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glos-shot"
    WlrLayershell.keyboardFocus: taken ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    mask: Region { width: shot.taken ? 0 : shot.width; height: shot.taken ? 0 : shot.height }

    function under(x: real, y: real): void {
        const w = Desk.boxes.find(b => x >= b.x && y >= b.y && x < b.x + b.width && y < b.y + b.height);
        // A window that reaches past the edge: only what is on the screen.
        const l = w ? Math.max(0, w.x) : 0, t = w ? Math.max(0, w.y) : 0;
        round = w && w.x >= 0 && w.y >= 0 && w.x + w.width <= width && w.y + w.height <= height ? w.round : 0;
        spot = w ? Qt.rect(l, t, Math.min(width, w.x + w.width) - l, Math.min(height, w.y + w.height) - t) : all;
    }
    function draw(x: real, y: real): void {
        x = Math.max(0, Math.min(width, x)); y = Math.max(0, Math.min(height, y));
        round = 0;
        spot = Qt.rect(Math.min(x, from.x), Math.min(y, from.y), Math.abs(x - from.x), Math.abs(y - from.y));
    }
    function take(): void {
        if (Desk.filming) {
            if (taken || spot.width < 32 || spot.height < 32) return;
            const part = spot, whole = spot === all || spot.width >= width && spot.height >= height;
            Desk.shooting = false;
            Film.start(part, screen, whole, round);
            return;
        }
        if (taken || !still.hasContent || spot.width < 4 || spot.height < 4) return;
        const part = Qt.rect(spot.x / width, spot.y / height, spot.width / width, spot.height / height), dots = still.sourceSize;
        const turned = (dots.width > dots.height) !== (width > height), size = turned ? Qt.size(dots.height, dots.width) : dots;
        const corner = round * size.width / width;
        const ok = still.grabToImage(got => { Snap.keep(got.image, part, corner); shot.taken = true; leave.start(); }, Qt.size(size.width / shot.devicePixelRatio, size.height / shot.devicePixelRatio)); // Qt counts in points here
        if (!ok) Desk.shooting = false;
    }

    // ---- What was on the screen when the key was pressed.
    Item {
        id: flat
        anchors.fill: parent
        opacity: frost.opacity
        ScreencopyView {
            id: still
            anchors.fill: parent
            captureSource: shot.visible ? shot.screen : null
            onHasContentChanged: if (hasContent) Desk.tell("glos_pointer()")
        }
    }
    Item {
        id: frost
        anchors.fill: parent
        visible: still.hasContent
        opacity: 0
        states: State { name: "on"; when: still.hasContent && !shot.taken; PropertyChanges { frost.opacity: 1 } }
        transitions: Transition { NumberAnimation { property: "opacity"; duration: 160; easing.type: Easing.OutCubic } }
        Item {
            anchors.fill: parent
            layer.enabled: true // frosted once, not at every move of the pointer
            MultiEffect {
                anchors.fill: parent
                source: still
                autoPaddingEnabled: false
                blurEnabled: true; blur: 1; blurMax: 40
                saturation: Look.black ? -0.5 : 0.1
            }
            Rectangle { anchors.fill: parent; color: Look.black ? Qt.rgba(8 / 255, 10 / 255, 14 / 255, 0.46) : Look.blue ? Qt.rgba(0, 62 / 255, 150 / 255, 0.34) : Look.night ? Qt.rgba(10 / 255, 16 / 255, 26 / 255, 0.40) : Qt.rgba(226 / 255, 240 / 255, 252 / 255, 0.34) }
        }
    }

    // ---- The clear piece. Once taken it goes to its place above the clock.
    Item {
        id: piece
        visible: still.hasContent && shot.spot.width > 0
        x: shot.spot.x; y: shot.spot.y
        width: shot.spot.width; height: shot.spot.height
        transformOrigin: Item.TopLeft
        component Melt: NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
        Behavior on x { enabled: !shot.drawing && !shot.taken && piece.width > 0; Melt {} }
        Behavior on y { enabled: !shot.drawing && !shot.taken && piece.width > 0; Melt {} }
        Behavior on width { enabled: !shot.drawing && !shot.taken && piece.width > 0; Melt {} }
        Behavior on height { enabled: !shot.drawing && !shot.taken && piece.width > 0; Melt {} }
        ClippingRectangle {
            anchors.fill: parent
            color: "transparent"
            radius: Math.max(shot.round, leave.running ? 8 / piece.scale : 0)
            ShaderEffectSource { x: -piece.x0; y: -piece.y0; width: shot.width; height: shot.height; sourceItem: still }
        }
        // While it travels, the picture in it stays the same.
        readonly property real x0: shot.taken ? shot.spot.x : x
        readonly property real y0: shot.taken ? shot.spot.y : y
        // Its rim: light, and a fine shade around that for a white window on white frost.
        component Rim: Rectangle { required property real far; anchors { fill: parent; margins: -far } radius: shot.round ? shot.round + far : 0; color: "transparent"; opacity: frost.opacity }
        Rim { far: 3; border { width: 1; color: Qt.rgba(0, 40 / 255, 90 / 255, 0.35) } }
        Rim { far: 2; border { width: 2; color: Desk.filming ? "#ff5a4d" : "white" } }
        Rim { far: 0; visible: shot.spot === shot.all; border { width: 2; color: Desk.filming ? "#ff5a4d" : "white" } } // the whole screen: the rim lies on its edge
    }
    ParallelAnimation {
        id: leave
        // The same place and size as the picture in the message that follows.
        readonly property real tall: Notices.pictureTall(shot.spot.width / Math.max(1, shot.spot.height))
        readonly property real to: Math.min(308 / shot.spot.width, tall / shot.spot.height)
        NumberAnimation { target: piece; property: "scale"; to: leave.to; duration: 320; easing.type: Easing.InOutCubic }
        NumberAnimation { target: piece; property: "x"; to: shot.width - 340 + (308 - shot.spot.width * leave.to) / 2; duration: 320; easing.type: Easing.InOutCubic }
        NumberAnimation { target: piece; property: "y"; to: shot.height - 90 - 96 - leave.tall - Desk.rise + (leave.tall - shot.spot.height * leave.to) / 2; duration: 320; easing.type: Easing.InOutCubic }
        onFinished: shot.finish()
    }
    property var kept: null // the file, once it is written
    Connections { target: Snap; function onKept(file) { shot.kept = { file: file, wide: shot.spot.width / Math.max(1, shot.spot.height) }; shot.finish(); } }
    function finish(): void {
        if (!kept || leave.running || !taken) return;
        const file = kept.file, wide = kept.wide;
        kept = null;
        Notices.quit(n => n.shot !== undefined);
        const open = where => Apps.openPath(where, where.endsWith("Screenshots"));
        Notices.add({ title: "Screenshot", text: file ? "Copied, and saved in Pictures" : "Copied, but it could not be saved. The disk may be full.", glyph: "picture", own: true, urgent: false, stay: 7000,
            shot: file ? Settings.file(file) : "", wide: wide, go: () => { if (file) open(file); },
            actions: file ? [{ text: "Show in folder", invoke: () => open(file.slice(0, file.lastIndexOf("/"))) }, { text: "Delete", invoke: () => Apps.throwAway(file, "Screenshot") }] : [] });
        gone.start();
    }
    Timer { id: gone; interval: 90; onTriggered: { Desk.shooting = false; piece.scale = 1; piece.x = Qt.binding(() => shot.spot.x); piece.y = Qt.binding(() => shot.spot.y); } }

    MouseArea {
        id: board
        anchors.fill: parent
        hoverEnabled: true
        focus: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.CrossCursor
        onEntered: if (!pressed) shot.under(mouseX, mouseY)
        onPressed: mouse => { if (mouse.button === Qt.RightButton) Desk.shooting = false; else { shot.from = Qt.point(mouse.x, mouse.y); shot.under(mouse.x, mouse.y); } }
        onPositionChanged: mouse => {
            if (!(mouse.buttons & Qt.LeftButton)) { shot.under(mouse.x, mouse.y); return; }
            if (!shot.drawing && Math.hypot(mouse.x - shot.from.x, mouse.y - shot.from.y) > 7) shot.drawing = true;
            if (shot.drawing) shot.draw(mouse.x, mouse.y);
        }
        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton) return;
            if (shot.drawing && (shot.spot.width < 8 || shot.spot.height < 8)) { shot.drawing = false; shot.under(mouse.x, mouse.y); return; } // changed their mind
            shot.take();
        }
        onCanceled: shot.drawing = false
        Keys.onEscapePressed: Desk.shooting = false
        Keys.onReturnPressed: shot.whole()
        Keys.onEnterPressed: shot.whole()
    }
    // A picture or a film, and what the film has to hear.
    Item {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 36 }
        width: ways.width + 12; height: 48
        opacity: frost.opacity
        visible: still.hasContent && !shot.taken && !shot.drawing
        TipGlass { anchors.fill: parent; radius: 24; drop: Qt.vector3d(5, 16, 0.3) }
        HoverHandler { cursorShape: Qt.ArrowCursor }
        Row {
            id: ways
            x: 6; y: 6
            spacing: 4
            component Way: Press {
                id: way
                property string path
                property string words
                property bool on: false
                width: (words ? word.implicitWidth + 24 : 0) + 38; height: 36
                name: words
                Slab { anchors.fill: parent; radius: 18; visible: way.on || way.lit; high: Qt.rgba(1, 1, 1, way.on ? 0.30 : 0.14); lit: Qt.vector3d(1, 0.7, way.on ? 0.8 : 0.3); ring: Qt.vector2d(0.8, way.on ? 0.34 : 0.14) }
                Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; size: 18; path: way.path }
                Words { id: word; x: 36; height: 36; size: 14; weight: Font.DemiBold; text: way.words }
            }
            Way { path: Icons.picture; words: "Picture"; on: !Desk.filming; onUsed: { Desk.filming = false; board.forceActiveFocus(); } }
            Way { path: Icons.film; words: "Film"; on: Desk.filming; onUsed: { Desk.filming = true; board.forceActiveFocus(); } }
            Rectangle { visible: Desk.filming; width: 1; height: 22; y: 7; color: Qt.rgba(1, 1, 1, 0.35) }
            Way { visible: Desk.filming; name: "Sound of the computer"; path: Icons.speaker + (Film.sound ? Icons.loud : Icons.mute); on: Film.sound; onUsed: { Settings.set("filmSound", !Film.sound); board.forceActiveFocus(); } }
            Way { visible: Desk.filming; name: "Microphone"; path: Film.voice ? Icons.mic : Icons.micOff; on: Film.voice; onUsed: { Settings.set("filmVoice", !Film.voice); board.forceActiveFocus(); } }
        }
    }
    // Print once more, or Enter: everything.
    function whole(): void { if (taken) return; drawing = false; round = 0; spot = all; take(); }
    Connections { target: Desk; function onShootAll() { shot.whole() } }
}
