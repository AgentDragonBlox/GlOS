import QtQuick

// A few choices side by side, one of them picked. 'options' are names, or { value, name, from, to } with a coloured dot.
Item {
    id: choice
    property var options: []
    property var value
    property string name
    signal picked(var value)

    implicitWidth: row.implicitWidth + 4; implicitHeight: 28
    Slab { anchors.fill: parent; radius: 14; high: Tone.well; dent: Qt.vector3d(1, 3, 0.28) }
    Row {
        id: row
        x: 2; y: 2
        spacing: 2
        Repeater {
            model: choice.options
            Press {
                id: chip
                required property var modelData
                readonly property var mine: modelData.value ?? modelData
                readonly property bool on: choice.value === mine
                readonly property bool dotted: modelData.from !== undefined
                name: modelData.name ?? modelData
                width: label.implicitWidth + 22 + (dotted ? 15 : 0); height: 24
                Accessible.role: Accessible.RadioButton
                Accessible.checked: on
                onUsed: choice.picked(mine)
                Slab { anchors.fill: parent; radius: 12; visible: chip.on; high: "white"; base: "#dff1fd"; lit: Qt.vector3d(1, 0, 1); drop: Qt.vector3d(1, 4, 0.35) }
                Rectangle { anchors.fill: parent; radius: 12; visible: !chip.on && chip.lit; color: Tone.under }
                Rectangle { anchors.fill: parent; radius: 12; visible: chip.activeFocus; color: "transparent"; border { width: 2; color: "#4aa8ee" } }
                Rectangle {
                    visible: chip.dotted
                    x: 7; anchors.verticalCenter: parent.verticalCenter
                    width: 13; height: 13; radius: 7
                    border { width: 1; color: Qt.rgba(0.4, 0.5, 0.6, 0.55) }
                    gradient: Gradient {
                        GradientStop { position: 0; color: chip.modelData.from ?? "white" }
                        GradientStop { position: 1; color: chip.modelData.to ?? "white" }
                    }
                }
                PageText { id: label; anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } wrapMode: Text.NoWrap; text: chip.name; color: chip.on ? "#04203a" : Tone.ink; font.weight: Font.Medium }
            }
        }
    }
}
