import QtQuick
import QtQuick.Effects

// A question over an app window. 'choices' are { name, go, blue }; the last one is what Enter does.
FocusScope {
    id: ask
    property bool open: false
    signal asked() // nobody should miss a question because its window is behind another one
    property string title
    property string text
    property var choices: []
    property bool careful: false // Enter alone does the first one: for a question whose answer cannot be taken back
    property bool clear: false // glass, instead of white. The window then cuts its page away under 'card'
    readonly property Item card: sheet
    property var was: null
    function show(title: string, text: string, choices: var): void {
        if (!open) was = Window.activeFocusItem;
        ask.title = title; ask.text = text; ask.choices = choices; open = true;
        forceActiveFocus();
        asked();
    }
    function close(): void { open = false; was?.forceActiveFocus() }

    anchors.fill: parent
    visible: open
    z: 21
    Keys.onEscapePressed: close()
    function plain(): void { const c = choices[careful ? 0 : choices.length - 1]; close(); c.go?.(); }
    // Tab and the arrows stay with the answers, and never reach the page behind.
    function step(by: int): void {
        const n = answers.count;
        let now = -1;
        for (let i = 0; i < n; i++) if (answers.itemAt(i).activeFocus) now = n - 1 - i;
        const next = now < 0 ? (by > 0 ? 0 : n - 1) : (now + by + n) % n;
        answers.itemAt(n - 1 - next).forceActiveFocus();
    }
    Keys.onReturnPressed: plain()
    Keys.onEnterPressed: plain()
    Keys.onTabPressed: step(1)
    Keys.onBacktabPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onLeftPressed: step(-1)
    Rectangle {
        id: shade
        anchors.fill: parent; radius: 22; color: Qt.rgba(0, 16 / 255, 40 / 255, 0.34)
        layer.enabled: ask.clear && ask.open
        layer.effect: ShaderEffect {
            property vector2d full: Qt.vector2d(shade.width, shade.height)
            property vector4d box: Qt.vector4d(sheet.x, sheet.y, sheet.width, sheet.height)
            property real radius: sheet.radius
            fragmentShader: "qrc:/glos/cut.frag.qsb"
        }
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: wheel => wheel.accepted = true }
    RectangularShadow { visible: !ask.clear; anchors.fill: sheet; offset.y: 14; radius: 20; blur: 40; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.4) }
    Slab {
        visible: ask.clear
        anchors.fill: sheet
        radius: sheet.radius
        high: Tone.night ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.52); base: Tone.night ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.34)
        lit: Qt.vector3d(1, 0.7, Tone.night ? 0.5 : 1); ring: Qt.vector2d(0.8, Tone.night ? 0.2 : 0.45); drop: Qt.vector3d(8, 26, 0.34)
    }
    Rectangle {
        id: sheet
        anchors.centerIn: parent
        width: Math.min(400, parent.width - 40); height: inside.height + 36
        radius: 20
        color: ask.clear ? "transparent" : Tone.night ? (Look.black || Tone.clear ? "#1a1e25" : "#0f2239") : "#f6fbfe"
        border { width: ask.clear ? 0 : 1; color: Qt.rgba(1, 1, 1, Tone.night ? 0.16 : 0.9) }
        Column {
            id: inside
            x: 22; y: 18
            width: parent.width - 44
            spacing: 6
            PageText { width: parent.width; size: 16; strong: true; text: ask.title }
            PageText { width: parent.width; faint: !ask.clear; text: ask.text; visible: text !== "" }
            Item { width: 1; height: 4 }
            Flow {
                width: parent.width
                layoutDirection: Qt.RightToLeft
                spacing: 8
                Repeater {
                    id: answers
                    model: [...ask.choices].reverse()
                    PageButton {
                        id: answer
                        required property var modelData
                        activeFocusOnTab: false
                        height: 32; blue: modelData.blue ?? false; clear: ask.clear; name: modelData.name
                        onUsed: { ask.close(); modelData.go?.(); }
                        Rectangle { visible: answer.activeFocus; anchors { fill: parent; margins: -1.5 } radius: height / 2; color: "transparent"; border { width: 2; color: "#2f9fe8" } }
                    }
                }
            }
        }
    }
}
