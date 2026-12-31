import QtQuick
import Quickshell.Widgets
import GlOS

InstallPage {
    id: page
    title: "Choose how GlOS looks"
    sub: "This window changes as you choose."
    readonly property bool sun: Settings.all.followSun ?? false
    PageText { id: a; size: 15; strong: true; text: "Glass style" }
    Row {
        id: styles
        y: 28
        width: parent.width
        spacing: 12
        Repeater {
            model: [["clear", "Clear"], ["blue", "Blue"], ["black", "Black"]]
            Press {
                id: style
                required property var modelData
                readonly property bool on: Look.glass === modelData[0]
                name: modelData[1]
                width: (styles.width - 24) / 3; height: 164
                Accessible.role: Accessible.RadioButton
                Accessible.checked: on
                onUsed: Settings.set("glass", modelData[0])
                InstallCard { anchors.fill: parent; radius: 18; on: style.on; shone: style.lit; edge: style.on ? 2.5 : 0 }
                // A small desktop with a window and the two bars, in the real glass of that style.
                ClippingRectangle {
                    id: desk
                    x: 7; y: 7; width: parent.width - 14; height: 118
                    radius: 12
                    color: "transparent"
                    component Piece: LensGlass {
                        view: picture; room: Qt.vector2d(desk.width, desk.height); at: Qt.vector2d(x, y)
                        glass: style.modelData[0]; night: Look.night
                    }
                    Image { id: wall; anchors.fill: parent; source: Look.night ? "night.jpg" : "day.jpg"; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(500, 0) }
                    ShaderEffectSource { id: picture; sourceItem: wall; visible: false }
                    Piece {
                        x: 22; y: 13; width: parent.width - 44; height: 74
                        radius: 10; rim: 12; pull: Qt.vector4d(-18, -22, -18, -22)
                        Rectangle { x: 26; y: 13; width: parent.width - 30; height: 57; radius: 7; color: Look.night ? Qt.rgba(12 / 255, 14 / 255, 18 / 255, 0.55) : Qt.rgba(1, 1, 1, 0.66) }
                    }
                    Piece { x: 6; y: 97; width: 74; height: 15; rim: 7; pull: Qt.vector4d(-10, -12, -10, -12) }
                    Piece { x: parent.width - 6 - width; y: 97; width: 34; height: 15; rim: 7; pull: Qt.vector4d(-10, -12, -10, -12) }
                }
                PageText { x: 14; y: 134; size: 15; strong: true; text: style.name }
            }
        }
    }
    PageText { id: b; y: 212; size: 15; strong: true; text: "Light or dark" }
    Slab {
        y: 240
        width: parent.width; height: 44
        high: Tone.well; dent: Qt.vector3d(1, 3, 0.28)
        Row {
            id: modes
            x: 4; y: 4
            spacing: 3
            Repeater {
                model: [["Light", !page.sun && !Look.night, () => { Settings.set("followSun", false); Settings.set("night", false); }], ["Dark", !page.sun && Look.night, () => { Settings.set("followSun", false); Settings.set("night", true); }], ["Follow the sun", page.sun, () => Settings.set("followSun", true)]]
                Press {
                    id: mode
                    required property var modelData
                    readonly property bool on: modelData[1]
                    name: modelData[0]
                    width: (page.width - 56 - 14) / 3; height: 36
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: on
                    onUsed: modelData[2]()
                    Slab { anchors.fill: parent; visible: mode.on; high: Qt.rgba(1, 1, 1, Tone.night ? 1 : 0.84); base: Tone.night ? "#dff1fd" : Qt.rgba(1, 1, 1, 0.62); lit: Qt.vector3d(1, 0.7, 1); ring: Qt.vector2d(0.8, 0.4); drop: Qt.vector3d(1, 4, 0.22) }
                    Rectangle { anchors.fill: parent; radius: 18; visible: mode.lit && !mode.on; color: Tone.under }
                    PageText { anchors.centerIn: parent; size: 15; font.weight: Font.Medium; color: mode.on ? "#04203a" : Tone.ink; text: mode.name }
                }
            }
        }
    }
    PageText { y: 300; size: 14; text: "You can change both later in Settings." }
}
