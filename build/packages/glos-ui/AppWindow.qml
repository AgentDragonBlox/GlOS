import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// The window every GlOS app starts from: a clear glass frame with a frosted middle.
// What an app puts inside lands in the frosted middle; 'frame' holds what sits on the clear glass.
Window {
    id: win

    default property alias contents: middle.data
    property alias frame: bezel.data
    // Where the middle starts, and how much glass stays below it.
    property real paneLeft: 190
    property real paneTop: 52
    property real paneBottom: 58
    readonly property real beyond: filled ? 13 : 0 // in full screen it runs past the edges, so only one corner is round
    readonly property rect pane: Qt.rect(paneLeft, paneTop, width - paneLeft - (filled ? 0 : 10) + beyond, height - paneTop - (filled && paneBottom === 10 ? -beyond : paneBottom))
    property real paneRadius: 13
    // The middle is a page to read on, instead of frosted glass.
    property bool paper: false
    // A page, but with the glass showing through wherever glass is wanted.
    property bool frosted: false
    // Without window buttons, for a window that has its own way out.
    property bool noButtons: false
    // Dark smoked glass.
    property bool smoke: false
    // Light glass that covers more, for small letters in many colours.
    property bool dense: false
    // Where the person wants glass: only at the edges, in the middle of the apps made for it, or in every middle.
    readonly property string glassWhere: Settings.all.glassWhere ?? "some"
    readonly property bool solidPage: glassWhere === "edges" || (paper && !frosted && glassWhere !== "all")
    readonly property color pageColor: glassWhere !== "edges" ? Tone.paper
        : smoke ? (Look.black ? "#0b0d11" : Look.blue ? "#0a1c36" : "#14171c")
        : !Look.night && (paper || !Look.black) ? "#fbfeff" : Look.black ? "#14171d" : Look.blue ? "#0c1c31" : "#181b20"
    readonly property bool dim: Look.night || Look.black
    readonly property color ink: dim ? "#f4faff" : "#04203a"
    // The usual corners, or square when the window fills the screen.
    readonly property bool filled: visibility === Window.Maximized || visibility === Window.FullScreen

    // Which window buttons are chosen: the glass ones, or coloured lights.
    readonly property bool lights: Settings.all.buttons === "lights"

    // Named so that no app has a function called the same: that one would run instead.
    function windowButton(name) {
        if (name === "Close") win.close();
        else if (name === "Minimise") win.showMinimized();
        else win.visibility === Window.Maximized ? win.showNormal() : win.showMaximized();
    }
    function rgba(r, g, b, a) { return Qt.vector4d(r / 255, g / 255, b / 255, a) }

    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    minimumWidth: 420
    minimumHeight: 280

    Frost {
        visible: !win.solidPage || win.pageColor.a < 1
        x: win.pane.x; y: win.pane.y
        width: win.pane.width; height: win.pane.height
        radius: win.paneRadius
    }

    ShaderEffect {
        id: glass
        anchors.fill: parent
        property vector2d full: Qt.vector2d(width, height)
        property real radius: win.filled ? 0 : 22
        property real dim: win.dim ? 1 : 0
        property vector2d pointer: Qt.vector2d(width * 0.24, 0)
        property vector4d tint: Look.black ? (Look.night ? win.rgba(4, 5, 8, Look.cover(0.24, 0.55)) : win.rgba(8, 10, 14, Look.cover(0.20, 0.55)))
            : Look.blue ? (Look.night ? win.rgba(8, 56, 124, Look.cover(0.24, 0.50)) : win.rgba(96, 180, 248, Look.cover(0.20, 0.55)))
            : Look.night ? win.rgba(15, 17, 21, Look.cover(0.17, 0.40)) : win.rgba(255, 255, 255, Look.cover(0.10, 0.45))
        property vector4d hole: Qt.vector4d(win.pane.x, win.pane.y, win.pane.width, win.pane.height)
        property real holeRadius: win.paneRadius
        fragmentShader: "qrc:/glos/window.frag.qsb"

        HoverHandler { onPointChanged: if (hovered && (Settings.all.shine ?? true)) glass.pointer = Qt.vector2d(point.position.x, point.position.y) }
        DragHandler { target: null; acceptedDevices: PointerDevice.AllDevices & ~PointerDevice.TouchScreen; onActiveChanged: if (active) win.startSystemMove() }
        // A finger moves it by its top only. Everywhere else it is scrolling, even where there is nothing more to scroll.
        Item { width: parent.width; height: 50; DragHandler { target: null; acceptedDevices: PointerDevice.TouchScreen; onActiveChanged: if (active) win.startSystemMove() } }
        TapHandler { onDoubleTapped: point => { if (point.position.y < 50) win.windowButton("Maximise") } }
    }

    ShaderEffect {
        x: win.pane.x - 12; y: win.pane.y - 12
        width: win.pane.width + 24; height: win.pane.height + 24
        property vector2d full: Qt.vector2d(width, height)
        property vector4d box: Qt.vector4d(12, 12, win.pane.width, win.pane.height)
        property real radius: win.paneRadius
        property vector4d edge: win.solidPage ? Qt.vector4d(0, 0, 0, 0) : win.smoke ? Qt.vector4d(0.30, 0.10, 0.09, 0.02) : win.dim ? Qt.vector4d(0.28, 0.09, 0.08, 0.02) : Qt.vector4d(0.95, 0.42, 0.22, 0.08)
        property vector3d glow: Qt.vector3d(glass.pointer.x - win.pane.x, glass.pointer.y - win.pane.y, win.solidPage ? 0 : Look.black ? 0.16 : 0.32)
        property vector3d shade: win.dim ? Qt.vector3d(0.22, 5, 1) : Qt.vector3d(0.18, 6, 1)
        property vector4d tint: win.solidPage ? Qt.vector4d(win.pageColor.r, win.pageColor.g, win.pageColor.b, win.pageColor.a)
            : win.smoke ? (Look.black ? win.rgba(5, 6, 9, Look.cover(Look.night ? 0.50 : 0.68, 0.24)) : Look.blue ? win.rgba(6, 26, 58, Look.cover(0.52, 0.16)) : win.rgba(12, 14, 18, Look.cover(0.46, 0.26)))
            : win.dense && !win.dim ? (Look.blue ? win.rgba(222, 241, 255, Look.cover(0.52, 0.30)) : win.rgba(255, 255, 255, Look.cover(0.46, 0.30)))
            : Look.black ? (win.paper && !Look.night ? win.rgba(238, 242, 247, 0.80) : win.rgba(5, 6, 9, 0.52)) // their words are dark by day
            : Look.blue ? (Look.night ? win.rgba(6, 24, 52, 0.44) : win.rgba(222, 241, 255, 0.40))
            : Look.night ? win.rgba(12, 14, 18, 0.44) : win.rgba(255, 255, 255, 0.37)
        fragmentShader: "qrc:/glos/pane.frag.qsb"

        Item {
            id: middle
            anchors.fill: parent
            anchors { margins: 12; rightMargin: 12 + win.beyond; bottomMargin: 12 + (win.paneBottom === 10 ? win.beyond : 0) }
            clip: true
        }
    }

    Item { id: bezel; anchors.fill: parent }
    Shortcut { sequence: "F11"; onActivated: win.windowButton("Maximise") }

    // The window buttons, as glass. They stay above menus and questions, so a window can always be put away or closed.
    ShaderEffect {
        z: 30
        visible: !win.lights && !win.noButtons
        anchors { top: parent.top; right: parent.right; topMargin: 13 - 12; rightMargin: 10 - 12 }
        width: 102 + 24; height: 26 + 24
        property vector2d full: Qt.vector2d(width, height)
        property vector4d box: Qt.vector4d(12, 12, 102, 26)
        property real radius: 13
        property vector4d edge: Qt.vector4d(0.9, 0.35, 0, 0)
        property vector3d shade: Qt.vector3d(0.2, 8, 2)
        property vector3d glow: Qt.vector3d(0, 0, 0)
        property vector4d tint: win.rgba(255, 255, 255, 0.28)
        fragmentShader: "qrc:/glos/pane.frag.qsb"

        Row {
            x: 14; y: 14
            spacing: 1
            Repeater {
                model: [
                    { name: "Minimise", wide: 30, glow: "#8fdcff", path: "M1 9h10" },
                    { name: "Maximise", wide: 30, glow: "#a6ee8c", path: win.filled ? "M3.5 3V1.5h7v7H9M1.5 3.5h7v7h-7z" : "M4 1.5h4A2.5 2.5 0 0 1 10.5 4v4A2.5 2.5 0 0 1 8 10.5H4A2.5 2.5 0 0 1 1.5 8V4A2.5 2.5 0 0 1 4 1.5z" },
                    { name: "Close", wide: 36, glow: "#ff6a55", path: "M2 2l8 8M10 2l-8 8" }
                ]
                Item {
                    id: button
                    required property var modelData
                    width: modelData.wide; height: 22
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.name

                    RectangularShadow {
                        anchors.fill: parent
                        visible: mouse.containsMouse
                        radius: 11; blur: 16; spread: 3
                        color: button.modelData.glow
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: mouse.containsMouse
                        radius: 11
                        color: button.modelData.glow
                    }
                    Shape {
                        anchors.centerIn: parent
                        width: 12; height: 12
                        scale: 10 / 12
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: win.ink
                            strokeWidth: 2
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin
                            PathSvg { path: button.modelData.path }
                        }
                    }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true // a hand that moves a little still clicks
                        onClicked: win.windowButton(button.modelData.name)
                    }
                }
            }
        }
    }

    // The same buttons as coloured lights. Their signs show under the pointer.
    Row {
        id: lamps
        z: 30
        visible: win.lights && !win.noButtons
        anchors { top: parent.top; right: parent.right; topMargin: 11; rightMargin: 10 }
        readonly property bool lit: win.active || over.hovered
        HoverHandler { id: over }
        Repeater {
            model: [
                { name: "Minimise", colour: "#febc2e", ink: "#7a4700", path: "M2 6h8", line: true },
                { name: "Maximise", colour: "#28c840", ink: "#0a5614", path: win.filled ? "M5.5 5.5V1.7L1.7 5.5zM6.5 6.5v3.8l3.8-3.8z" : "M2.6 2.6h4.7L2.6 7.3zM9.4 9.4H4.7l4.7-4.7z", line: false },
                { name: "Close", colour: "#ff5f57", ink: "#7d0c08", path: "M2.9 2.9l6.2 6.2M9.1 2.9l-6.2 6.2", line: true }
            ]
            Item {
                id: lamp
                required property var modelData
                width: 24; height: 30
                Accessible.role: Accessible.Button
                Accessible.name: modelData.name

                RectangularShadow { anchors.fill: dot; offset.y: 1; radius: 7; blur: 3; color: Qt.rgba(0, 20 / 255, 60 / 255, 0.24) }
                Rectangle {
                    id: dot
                    anchors.centerIn: parent
                    width: 14; height: 14; radius: 7
                    color: lamps.lit ? lamp.modelData.colour : win.dim ? Qt.rgba(176 / 255, 188 / 255, 204 / 255, 0.42) : Qt.rgba(62 / 255, 86 / 255, 116 / 255, 0.42)
                    border { width: 0.6; color: Qt.rgba(0, 0, 0, 0.17) }
                    Rectangle {
                        visible: lamps.lit
                        x: 2; y: 0.8; width: 10; height: 6; radius: 4
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.5) }
                            GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                        }
                    }
                }
                Shape {
                    visible: over.hovered
                    anchors.centerIn: parent
                    width: 12; height: 12
                    scale: 10 / 12
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: lamp.modelData.line ? lamp.modelData.ink : "transparent"
                        strokeWidth: lamp.modelData.line ? 1.9 : -1
                        fillColor: lamp.modelData.line ? "transparent" : lamp.modelData.ink
                        capStyle: ShapePath.RoundCap
                        PathSvg { path: lamp.modelData.path }
                    }
                }
                MouseArea { anchors.fill: parent; preventStealing: true; onClicked: win.windowButton(lamp.modelData.name) }
            }
        }
    }
}
