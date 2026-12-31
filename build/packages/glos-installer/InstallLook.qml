import QtQuick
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
            model: [["clear", "Clear", Qt.rgba(1, 1, 1, Look.night ? 0.16 : 0.34)], ["blue", "Blue", Look.night ? Qt.rgba(14 / 255, 86 / 255, 184 / 255, 0.62) : Qt.rgba(40 / 255, 140 / 255, 232 / 255, 0.62)], ["black", "Black", Qt.rgba(10 / 255, 12 / 255, 17 / 255, 0.66)]]
            Press {
                id: style
                required property var modelData
                readonly property bool on: Look.glass === modelData[0]
                name: modelData[1]
                width: (styles.width - 24) / 3; height: 164
                Accessible.role: Accessible.RadioButton
                Accessible.checked: on
                onUsed: Settings.set("glass", modelData[0])
                Rectangle { anchors.fill: parent; radius: 18; color: Plan.card; border { width: style.on ? 2.5 : 0; color: "#2f9fe8" } }
                Rectangle { anchors.fill: parent; radius: 18; visible: style.lit && !style.on; color: Tone.under }
                Item {
                    x: 7; y: 7; width: parent.width - 14; height: 118
                    Image { anchors.fill: parent; source: Look.night ? "night.jpg" : "day.jpg"; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(500, 0) }
                    Rectangle {
                        x: 20; y: 16; width: parent.width - 60; height: 74; radius: 11
                        color: style.modelData[2]; border { width: 1; color: Qt.rgba(1, 1, 1, 0.5) }
                        Rectangle { x: 30; y: 15; width: parent.width - 35; height: 54; radius: 7; color: Look.night || style.modelData[0] === "black" ? Qt.rgba(12 / 255, 14 / 255, 18 / 255, 0.6) : Qt.rgba(1, 1, 1, 0.62) }
                    }
                    Rectangle { x: 20; y: 97; width: 90; height: 14; radius: 7; color: style.modelData[2]; border { width: 1; color: Qt.rgba(1, 1, 1, 0.5) } }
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
                    Slab { anchors.fill: parent; visible: mode.on; high: "white"; base: "#dff1fd"; lit: Qt.vector3d(1, 0, 1); drop: Qt.vector3d(1, 4, 0.35) }
                    Rectangle { anchors.fill: parent; radius: 18; visible: mode.lit && !mode.on; color: Tone.under }
                    PageText { anchors.centerIn: parent; size: 15; font.weight: Font.Medium; color: mode.on ? "#04203a" : Tone.ink; text: mode.name }
                }
            }
        }
    }
    PageText { y: 300; size: 14; text: "You can change both later in Settings." }
}
