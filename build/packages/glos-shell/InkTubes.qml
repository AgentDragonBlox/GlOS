import GlOS
import QtQuick
import QtQuick.Shapes

// What is left in a printer, as coloured water in glass tubes.
Row {
    id: tubes
    property var inks: []
    readonly property string dark: Tone.night ? "#59636f" : "#2b323c" // black ink, still seen on a dark page
    spacing: 14

    // Printers say the colour as a name, as #rrggbb, or as several of those for a cartridge with more than one.
    function water(ink: var): var {
        const many = (ink.colour.match(/#[0-9a-f]{6}/g) ?? []).map(c => ({ "#000000": dark, "#00ffff": "#19b4e6", "#ff00ff": "#de3d8c", "#ffff00": "#f4c51c" })[c] ?? c);
        if (many.length) return many;
        const said = (ink.colour + " " + ink.name).toLowerCase();
        for (const [word, colour] of [["cyan", "#19b4e6"], ["magenta", "#de3d8c"], ["yellow", "#f4c51c"], ["black", dark], ["red", "#d8433a"], ["blue", "#2f6fe0"], ["green", "#3faa4a"], ["gr", "#8b96a1"]])
            if (said.includes(word)) return [colour];
        return /col|tri/.test(said) ? ["#19b4e6", "#de3d8c", "#f4c51c"] : ["#6b7c8c"];
    }
    Repeater {
        model: tubes.inks
        Column {
            id: one
            required property var modelData
            readonly property var colours: tubes.water(modelData)
            readonly property bool known: modelData.level >= 0
            width: Math.max(44, name.implicitWidth)
            spacing: 3
            Accessible.role: Accessible.StaticText
            Accessible.name: name.text + " " + much.text
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 34; height: 88
                Slab { anchors.fill: parent; radius: 13; high: Tone.well; dent: Qt.vector3d(2, 5, 0.3); ring: Qt.vector2d(1, 0.35) }
                Item {
                    id: inside
                    x: 4; y: 4; width: 26; height: 80
                    readonly property real full: one.known ? Math.max(0.06, one.modelData.level / 100) : 0
                    property real now: 0
                    Component.onCompleted: now = Qt.binding(() => full)
                    Behavior on now { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
                    Row {
                        anchors.bottom: parent.bottom
                        Repeater {
                            model: one.colours
                            Shape {
                                id: part
                                required property var modelData
                                required property int index
                                readonly property bool first: index === 0
                                readonly property bool last: index === one.colours.length - 1
                                width: 26 / one.colours.length; height: 80 * inside.now
                                preferredRendererType: Shape.CurveRenderer
                                // Its top bends down in the middle, as water in glass does.
                                ShapePath {
                                    strokeWidth: -1
                                    fillGradient: LinearGradient { y1: 0; y2: part.height; GradientStop { position: 0; color: Qt.lighter(part.modelData, 1.25) } GradientStop { position: 1; color: Qt.darker(part.modelData, 1.12) } }
                                    PathSvg { path: { const w = part.width, h = part.height, r = Math.min(9, h / 2), a = part.first ? r : 0, b = part.last ? r : 0; return `M0 0Q${w / 2} ${Math.min(5, h / 3)} ${w} 0V${h - b}${b ? `A${b} ${b} 0 0 1 ${w - b} ${h}` : ""}H${a}${a ? `A${a} ${a} 0 0 1 0 ${h - a}` : ""}Z` } }
                                }
                            }
                        }
                    }
                }
                Rectangle { x: 8; y: 8; width: 6; height: parent.height - 16; radius: 3; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.6) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.08) } } }
            }
            PageText { id: name; anchors.horizontalCenter: parent.horizontalCenter; wrapMode: Text.NoWrap; faint: true; text: one.modelData.name.replace(/\b(ink|toner|cartridge|supply|bottle|tank)s?\b/gi, "").replace(/\s+/g, " ").trim().split(" ").slice(0, 2).join(" ") || "Ink" }
            PageText { id: much; anchors.horizontalCenter: parent.horizontalCenter; wrapMode: Text.NoWrap; strong: true; color: one.known && one.modelData.level <= 10 ? Tone.wrong : Tone.ink; text: one.known ? one.modelData.level + "%" : "?" }
        }
    }
}
