import GlOS
import QtQuick
import QtQuick.Shapes

SetPage {
    id: page
    title: "Appearance"
    help: "Changes show straight away."
    Row {
        id: modes
        width: parent.width
        spacing: 10
        readonly property bool sun: Settings.all.followSun ?? false
        Repeater {
            model: [
                { name: "Light", stops: [["#1f7fd6", 0], ["#8fd3f7", 0.6], ["#7cc93f", 0.61], ["#58b32c", 1]], on: !modes.sun && !Look.night, go: () => { Settings.set("followSun", false); Settings.set("night", false); } },
                { name: "Dark", stops: [["#071a3a", 0], ["#14606a", 0.6], ["#124a3a", 0.61], ["#0d3b2e", 1]], on: !modes.sun && Look.night, go: () => { Settings.set("followSun", false); Settings.set("night", true); } },
                { name: "Follow the sun", stops: null, on: modes.sun, go: () => Settings.set("followSun", true) }
            ]
            Press {
                id: mode
                required property var modelData
                name: modelData.name
                width: (modes.width - 20) / 3; height: 98 + (Tone.text - 1) * 20
                Accessible.role: Accessible.RadioButton
                Accessible.checked: modelData.on
                onUsed: modelData.go()
                Rectangle { anchors.fill: parent; radius: 13; color: Tone.card; border { width: mode.modelData.on ? 2.5 : 0; color: "#2f9fe8" } }
                Rectangle { anchors.fill: parent; radius: 13; visible: mode.lit && !mode.modelData.on; color: Tone.under; opacity: 0.7 }
                Rectangle {
                    x: 6; y: 6; width: parent.width - 12; height: 62; radius: 8
                    color: "#5cb8f2"
                    gradient: mode.modelData.stops ? scene : null
                    Gradient {
                        id: scene
                        GradientStop { position: mode.modelData.stops?.[0][1] ?? 0; color: mode.modelData.stops?.[0][0] ?? "white" }
                        GradientStop { position: mode.modelData.stops?.[1][1] ?? 0; color: mode.modelData.stops?.[1][0] ?? "white" }
                        GradientStop { position: mode.modelData.stops?.[2][1] ?? 0; color: mode.modelData.stops?.[2][0] ?? "white" }
                        GradientStop { position: mode.modelData.stops?.[3][1] ?? 1; color: mode.modelData.stops?.[3][0] ?? "white" }
                    }
                    Shape {
                        id: slant
                        visible: !mode.modelData.stops
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: -1
                            fillColor: "#0a2350"
                            startX: slant.width / 2 + 6; startY: 0
                            PathLine { x: slant.width - 8; y: 0 }
                            PathArc { x: slant.width; y: 8; radiusX: 8; radiusY: 8 }
                            PathLine { x: slant.width; y: slant.height - 8 }
                            PathArc { x: slant.width - 8; y: slant.height; radiusX: 8; radiusY: 8 }
                            PathLine { x: slant.width / 2 - 6; y: slant.height }
                        }
                    }
                    Rectangle { x: 11; y: 11; width: parent.width * 0.5; height: 40; radius: 7; color: Qt.rgba(1, 1, 1, 0.42); Rectangle { x: 4; width: parent.width - 8; height: 1; color: "white" } }
                }
                PageText { x: 12; y: 74; strong: true; text: mode.name; wrapMode: Text.NoWrap; elide: Text.ElideRight; width: parent.width - 18 }
            }
        }
    }
    SetGroup {
        SetRow {
            name: "Glass style"; help: "For every piece of glass in GlOS."
            Choice { name: "Glass style"; value: Look.glass; onPicked: v => Settings.set("glass", v); options: [{ value: "clear", name: "Clear", from: "#ffffff", to: "#b9d3e4" }, { value: "blue", name: "Blue", from: "#5db4f0", to: "#1767b4" }, { value: "black", name: "Black", from: "#59616d", to: "#0b0e13" }] }
        }
        SetRow { name: "Glass strength"; help: "Frosted makes text easier to read."; Range { name: "Glass strength"; width: page.width < 440 ? 150 : 274; value: Look.strength; now: value < 25 ? "See-through" : value < 75 ? "Balanced" : "Frosted"; onMoved: v => Settings.set("strength", Math.round(v)) } }
        SetRow {
            name: "Where glass appears"
            help: where.value === "edges" ? "Edges and bars are glass. Pages are solid." : where.value === "all" ? "Every GlOS window is glass right through." : "Edges, bars and the pages of some apps."
            Choice { id: where; name: "Where glass appears"; options: [{ value: "edges", name: "Edges" }, { value: "some", name: "Some pages" }, { value: "all", name: "Everywhere" }]; value: Settings.all.glassWhere ?? "some"; onPicked: v => Settings.set("glassWhere", v) }
        }
        SetRow { name: "Window buttons"; Choice { name: "Window buttons"; options: [{ value: "glass", name: "Glass" }, { value: "lights", name: "Lights" }]; value: Settings.all.buttons ?? "glass"; onPicked: v => Settings.set("buttons", v) } }
    }
    SetGroup {
        SetRow { name: "Bend what is behind the glass"; help: "Turn off for flat glass."; Flip { name: "Bend what is behind the glass"; on: Settings.all.bend ?? true; onUsed: Settings.set("bend", !on) } }
        SetRow { name: "Simpler glass when busy"; help: "Keeps movement smooth. The full glass comes back by itself."; Flip { name: "Simpler glass when busy"; on: Settings.all.glassEase ?? true; onUsed: Settings.set("glassEase", !on) } }
        SetRow { name: "Light follows the pointer"; help: "A soft highlight moves across the glass."; Flip { name: "Light follows the pointer"; on: Settings.all.shine ?? true; onUsed: Settings.set("shine", !on) } }
    }
}
