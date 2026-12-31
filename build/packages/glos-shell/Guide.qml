import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// The shortcuts, on a keyboard of glass: the keys that do something are lit, and say what. Windows + K opens and closes it,
// and its keys can be clicked.
PanelWindow {
    id: guide

    property string way: "super" // the key that is held: super, ctrl or alt

    readonly property bool narrow: (screen?.width ?? 1440) < 1180 // no room for the mouse beside it
    readonly property real unit: Math.floor(Math.min(69, ((screen?.width ?? 1440) - 72) / (narrow ? 15 : 17.6)))
    readonly property bool small: unit < 57
    readonly property int gap: unit > 56 ? 6 : 4
    readonly property real tall: Math.round(unit * (small ? 1.2 : 0.94)) // small keys are taller, for the words
    readonly property real low: Math.round(unit * (small ? 0.8 : 0.66)) // the row of F keys
    readonly property int wide: Math.ceil((unit * (narrow ? 15 : 17.6) - gap + 48) / 6) * 6
    readonly property int high: Math.ceil((78 + low + 5 * tall + 18) / 6) * 6

    screen: Desk.eye
    visible: Desk.guide && !Desk.locked
    onVisibleChanged: if (visible) { way = "super"; board.forceActiveFocus() }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: wide + 78; implicitHeight: high + 78
    WlrLayershell.layer: Desk.layer
    WlrLayershell.namespace: "glos-guide"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    mask: Region { x: 39; y: 39; width: guide.wide; height: guide.high; radius: 28 }
    HyprlandFocusGrab { windows: [guide]; active: guide.visible; onCleared: Desk.guide = false }

    function use(does: var): void { Desk.guide = false; if (does) { after.does = does; after.restart(); } }
    Timer { id: after; property var does; interval: 160; onTriggered: does() } // the app behind is in use again by then

    // ---- What the keys do. Letters go by what is printed on the person's own keyboard.
    readonly property var works: ({
        super: {
            super: ["Start menu", () => Desk.toggle("start")], tab: ["Open windows", () => Desk.showWindows(Settings.all.view ?? "flat")], enter: ["Terminal", () => Apps.open(Apps.named("Terminal"))],
            print: ["Screenshot", () => Desk.shoot(false)], s: ["Screen-\nshot", () => Desk.shoot(false)], "1": ["Desktop 1", () => Spaces.go("1")], "2": ["Desktop 2", () => Spaces.go("2")], "3": ["Desktop 3", () => Spaces.go("3")], "4": ["and so on"], r: [Film.on ? "Stop recording" : "Record screen", () => Desk.film()], l: ["Lock", () => Desk.lock()], m: ["Show desktop", () => Windows.showDesktop()],
            k: ["All keys", null], minus: ["Magnify less", () => Desk.tell("glos_zoom(-1)")], equal: ["Magnify", () => Desk.tell("glos_zoom(1)")], v: ["Copied before", () => Desk.showClips(false)], ".": ["Emoji", () => Desk.showClips(true)], a: ["Read aloud", () => Quickshell.execDetached(["/usr/lib/glos/glos-aloud", "say"])], u: ["Access-\nibility", () => Apps.settings("Accessibility")], space: Boards.second ? ["Other keyboard", () => Boards.swap()] : null, q: ["Close window", () => Desk.tell("hl.dispatch(hl.dsp.window.close())")],
            left: ["Left half", () => Desk.tell('glos_press("left")')], right: ["Right half", () => Desk.tell('glos_press("right")')],
            up: ["Fill screen", () => Desk.tell('glos_press("up")')], down: ["Smaller", () => Desk.tell('glos_press("down")')], shift: Desk.screens.length > 1 ? ["+ \u2190 \u2192 Other screen", () => Desk.tell("glos_across()")] : undefined
        },
        ctrl: { space: ["Search", () => Desk.toggle("find")], a: ["Select all"], c: ["Copy"], x: ["Cut"], v: ["Paste"], z: ["Undo"], f: ["Find"], n: ["New window"], t: ["New tab"], w: ["Close tab"], s: ["Save"], p: ["Print"] },
        alt: { tab: ["Next window"], f4: ["Close"], left: ["Back"], right: ["Forward"] }
    })
    readonly property var now: works[way]

    Typist { id: typist; layout: Boards.now }
    // Rows of { id, say, wide }. A layout without Latin letters gets those too: the shortcuts are named by them.
    readonly property var rows: {
        const own = typist.rows, n = own.length, latin = own.some(r => r.some(k => k.low === "l"));
        const letters = (back, room, plain) => {
            const row = latin ? own[n - back]?.map(k => k.low) ?? [] : [...plain];
            return Array.from({ length: room }, (_, i) => ({ id: row[i] ?? "none" + back + i, say: (row[i] ?? "").toUpperCase(), wide: 1 }));
        };
        const key = (id, say, wide) => ({ id: id, say: say, wide: wide ?? 1 });
        return [
            [key("esc", "Esc"), ...Array.from({ length: 12 }, (_, i) => key("f" + (i + 1), "F" + (i + 1))), key("print", "Print", 2)],
            [key("grave", ""), ...[..."1234567890"].map(c => key("n" + c, c)), key("minus", ""), key("equal", ""), key("back", "", 2)],
            [key("tab", "Tab", 1.5), ...letters(3, 12, "qwertyuiop"), key("slash", "", 1.5)],
            [key("caps", "", 1.75), ...letters(2, 11, "asdfghjkl"), key("enter", "Enter", 2.25)],
            [key("shift", "", 2), ...letters(1, 10, "zxcvbnm"), key("shift2", ""), key("up", "\u2191"), key("del", "")],
            [key("ctrl", "Ctrl", 1.25), key("fn", ""), key("super", "", 1.25), key("alt", "Alt", 1.25), key("space", "", 5.25), key("altgr", ""), key("ctrl2", ""), key("left", "\u2190"), key("down", "\u2193"), key("right", "\u2192")]
        ];
    }

    Sheet { x: 39; y: 39; width: guide.wide; height: guide.high; radius: 28 }
    Item {
        id: board
        x: 39 + 24; y: 39 + 18
        width: guide.wide - 48
        focus: true
        Keys.onPressed: event => {
            const to = { [Qt.Key_Control]: "ctrl", [Qt.Key_Alt]: "alt", [Qt.Key_Meta]: "super", [Qt.Key_Super_L]: "super" }[event.key];
            if (to) guide.way = to;
            else if (event.key === Qt.Key_Escape) Desk.guide = false;
        }

        // Which key is held.
        Row {
            spacing: 6
            Repeater {
                model: [{ way: "super", name: "Windows" }, { way: "ctrl", name: "Ctrl" }, { way: "alt", name: "Alt" }]
                Press {
                    id: tab
                    required property var modelData
                    readonly property bool on: guide.way === modelData.way
                    width: Math.max(72, tabName.implicitWidth + 32); height: 32
                    name: modelData.name
                    onUsed: guide.way = modelData.way
                    Key { anchors.fill: parent; radius: 16; on: tab.on; lit2: tab.lit }
                    Words { id: tabName; anchors.fill: parent; align: Text.AlignHCenter; size: 13.5; weight: tab.on ? Font.DemiBold : Font.Medium; text: tab.name }
                }
            }
        }
        // The cap of a key.
        component Key: Slab {
            property bool on: false
            property bool lit2: false
            readonly property bool blue: on && !Look.black
            glossy: blue
            high: blue ? (lit2 ? "#8ce0ff" : "#6fd6ff") : on ? Qt.rgba(1, 1, 1, lit2 ? 0.36 : 0.28) : Qt.rgba(1, 1, 1, lit2 ? 0.16 : 0.07)
            upper: blue ? (lit2 ? "#2f9df2" : "#1d8fe6") : high
            lower: blue ? (lit2 ? "#1c84dc" : "#0e74cb") : high
            base: blue ? "#3fb4f2" : high
            lit: Qt.vector3d(1, 0.7, on ? 0.9 : 0.35)
            ring: Qt.vector2d(0.8, on ? 0.3 : 0.12)
        }

        Column {
            y: 46
            spacing: guide.gap
            Repeater {
                model: guide.rows
                Row {
                    id: row
                    required property var modelData
                    required property int index
                    spacing: guide.gap
                    Repeater {
                        model: row.modelData
                        Press {
                            id: key
                            required property var modelData
                            readonly property var does: guide.now[modelData.id] ?? null
                            readonly property bool held: modelData.id === guide.way // the key that goes with all of these
                            width: modelData.wide * guide.unit - guide.gap
                            height: (row.index === 0 ? guide.low : guide.tall) - guide.gap
                            enabled: !!does?.[1] || ["ctrl", "alt", "super"].includes(modelData.id)
                            visible: true
                            name: (modelData.say || modelData.id) + (does ? ": " + does[0] : "")
                            onUsed: { if (guide.way !== modelData.id && ["ctrl", "alt", "super"].includes(modelData.id)) guide.way = modelData.id; else if (does?.[1]) guide.use(does[1]) }
                            Key {
                                anchors.fill: parent
                                radius: guide.unit > 56 ? 13 : 9
                                on: key.does !== null || key.held
                                lit2: key.lit
                            }
                            Words {
                                x: guide.small ? 5 : 8; y: row.index === 0 && key.does ? 3 : 5
                                height: 16
                                size: Math.min(12.5, guide.unit * 0.19)
                                opacity: key.does || key.held ? 1 : 0.55
                                text: key.modelData.say
                            }
                            Glyph { visible: key.modelData.id === "super"; x: guide.small ? 5 : 8; y: guide.small ? 6 : 8; size: 13; solid: true; path: "M3 4h8v7H3zM13 4h8v7h-8zM3 13h8v7H3zM13 13h8v7h-8z" }
                            Words {
                                visible: key.does !== null
                                x: guide.small ? 4 : 7; anchors { bottom: parent.bottom; bottomMargin: row.index === 0 ? 3 : 5 }
                                width: parent.width - (guide.small ? 4 : 10); height: implicitHeight
                                size: guide.small ? 9 : Math.min(11.25, guide.unit * 0.165); lines: 2
                                weight: Font.DemiBold
                                text: key.does?.[0] ?? ""
                            }
                        }
                    }
                }
            }
        }

        // The mouse beside it: with the Windows key held, a window can be taken anywhere.
        Item {
            id: mouse
            visible: !guide.narrow
            readonly property bool on: guide.way === "super"
            width: guide.unit * 2.1; height: guide.tall * 3
            x: parent.width - width; y: 46 + guide.low + guide.tall + guide.gap
            Key { anchors.fill: parent; radius: width / 2 }
            Repeater {
                model: ["Move window", "Resize window"]
                Item {
                    id: half
                    required property string modelData
                    required property int index
                    x: index * (mouse.width / 2 + 1.5); width: mouse.width / 2 - 1.5; height: mouse.height * 0.52
                    visible: mouse.on
                    clip: true // each is a piece of the whole mouse, so it has its shape
                    Rectangle {
                        x: -half.x + 1; y: 1
                        width: mouse.width - 2; height: mouse.height - 2
                        radius: width / 2
                        border { width: 1; color: Qt.rgba(1, 1, 1, 0.5) }
                        gradient: Gradient {
                            GradientStop { position: 0; color: Look.black ? "#50ffffff" : "#6fd6ff" }
                            GradientStop { position: 0.26; color: Look.black ? "#48ffffff" : "#1d8fe6" }
                            GradientStop { position: 0.27; color: Look.black ? "#40ffffff" : "#0e74cb" }
                            GradientStop { position: 0.52; color: Look.black ? "#48ffffff" : "#3fb4f2" }
                        }
                    }
                    Words { x: half.index ? 5 : 12; width: parent.width - 16; anchors { bottom: parent.bottom; bottomMargin: 7 } height: implicitHeight; align: Text.AlignHCenter; lines: 2; size: 11.25; weight: Font.DemiBold; text: half.modelData }
                }
            }
            Rectangle { x: parent.width / 2 - 4; y: parent.height * 0.16; width: 8; height: 26; radius: 4; color: Qt.rgba(4 / 255, 30 / 255, 60 / 255, 0.6); border { width: 1; color: Qt.rgba(1, 1, 1, 0.5) } }
        }
    }
}
