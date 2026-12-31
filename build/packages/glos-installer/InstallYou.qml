import QtQuick
import Quickshell.Widgets
import GlOS

InstallPage {
    id: page
    title: "Who will use this computer?"
    sub: "You can add other people later in Settings."
    readonly property var hues: [["", "Blue", "#1b7fd6", "#6fd0fb"], ["green", "Green", "#12825a", "#7fe3a6"], ["violet", "Violet", "#5a3fc0", "#b79cff"], ["coral", "Coral", "#c93a55", "#ffab8f"], ["gold", "Gold", "#c07408", "#ffd978"]]
    start: who.input

    Column {
        id: side
        width: 140
        spacing: 14
        Slab {
            width: 140; height: 140; radius: 32
            high: Qt.rgba(1, 1, 1, Tone.night ? 0.20 : 0.56); base: Qt.rgba(1, 1, 1, Tone.night ? 0.10 : 0.30); lit: Qt.vector3d(1, 0.7, Tone.night ? 0.5 : 1); ring: Qt.vector2d(0.8, Tone.night ? 0.2 : 0.45); drop: Qt.vector3d(3, 12, 0.24)
            ClippingRectangle {
                anchors { fill: parent; margins: 7 }
                radius: 26
                color: "transparent"
                Image { anchors.fill: parent; source: Plan.hue ? "icons/face-" + Plan.hue + ".png" : "icons/install-face.png"; sourceSize: Qt.size(300, 300); mipmap: true }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 7
            Repeater {
                model: page.hues
                Press {
                    id: dot
                    required property var modelData
                    readonly property bool on: Plan.hue === modelData[0]
                    name: modelData[1]
                    width: 22; height: 22
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: on
                    onUsed: Plan.hue = modelData[0]
                    Rectangle { visible: dot.on || dot.activeFocus; anchors { fill: parent; margins: -3.5 } radius: width / 2; color: "transparent"; border { width: 2; color: "#2f9fe8" } }
                    Rectangle { anchors.fill: parent; radius: 11; gradient: Gradient { GradientStop { position: 0; color: dot.modelData[2] } GradientStop { position: 1; color: dot.modelData[3] } } }
                }
            }
        }
    }
    component Line: Column {
        property string name
        width: parent.width
        spacing: 5
        PageText { size: 14; strong: true; text: parent.name }
    }
    Column {
        x: 172
        width: parent.width - x
        spacing: 14
        Line {
            name: "Your name"
            Field { id: who; width: parent.width; height: 38; onPage: true; clear: true; path: ""; hint: "Your name"; text: Plan.person; input.maximumLength: 60; input.validator: RegularExpressionValidator { regularExpression: /[^:,=\t]*/ } onTyped: Plan.person = text; onAccepted: pc.input.forceActiveFocus() }
        }
        Line {
            name: "Name for this computer"
            Field { id: pc; width: parent.width; height: 38; onPage: true; clear: true; path: ""; hint: "my-computer"; text: Plan.host; input.maximumLength: 40; onTyped: { const at = input.cursorPosition; text = text.toLowerCase().replace(/[ _]/g, "-").replace(/[^a-z0-9-]/g, "").replace(/^-+/, ""); input.cursorPosition = Math.min(at, text.length); Plan.host = text.replace(/-+$/, ""); } onAccepted: word.input.forceActiveFocus() }
        }
        Line {
            name: "Password"
            Field {
                id: word
                width: parent.width; height: 38; onPage: true; clear: true; path: ""; secret: !eye.open; hint: "At least " + Plan.least + " characters"; text: Plan.password; input.maximumLength: 200
                onTyped: Plan.password = text
                onAccepted: Window.window.next()
                Press {
                    id: eye
                    property bool open: false
                    name: open ? "Hide the password" : "Show the password"
                    anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                    width: 30; height: 30
                    onUsed: open = !open
                    Rectangle { anchors.fill: parent; radius: 15; visible: eye.lit; color: Tone.under }
                    Glyph { anchors.centerIn: parent; size: 17; color: eye.open ? "#2f8fe0" : Tone.faint; path: "M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z" }
                }
            }
            PageText { width: parent.width; faint: true; text: Plan.lock && Plan.password && Plan.password.length < Plan.least ? "Use at least " + Plan.least + " characters. It also opens the disk." : "You\u2019ll need it to sign in and to install apps." }
        }
        Item {
            width: parent.width; height: 42
            PageText { width: parent.width - 60; size: 14; strong: true; text: "Lock the disk" }
            PageText { y: 21; width: parent.width - 60; faint: true; text: "Nobody can read your files if the computer is lost. It asks for your password when it starts." }
            Flip { anchors { right: parent.right; top: parent.top; topMargin: 6 } name: "Lock the disk"; on: Plan.lock; onUsed: Plan.lock = !Plan.lock }
        }
    }
}
