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
    Rectangle { anchors.fill: parent; radius: 22; color: Qt.rgba(0, 16 / 255, 40 / 255, 0.34) }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: wheel => wheel.accepted = true }
    RectangularShadow { anchors.fill: sheet; offset.y: 14; radius: 20; blur: 40; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.4) }
    Rectangle {
        id: sheet
        anchors.centerIn: parent
        width: Math.min(400, parent.width - 40); height: inside.height + 36
        radius: 20
        color: Tone.night ? (Look.black || Tone.clear ? "#1a1e25" : "#0f2239") : "#f6fbfe"
        border { width: 1; color: Qt.rgba(1, 1, 1, Tone.night ? 0.16 : 0.9) }
        Column {
            id: inside
            x: 22; y: 18
            width: parent.width - 44
            spacing: 6
            PageText { width: parent.width; size: 16; strong: true; text: ask.title }
            PageText { width: parent.width; faint: true; text: ask.text; visible: text !== "" }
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
                        height: 32; blue: modelData.blue ?? false; name: modelData.name
                        onUsed: { ask.close(); modelData.go?.(); }
                        Rectangle { visible: answer.activeFocus; anchors { fill: parent; margins: -3 } radius: height / 2; color: "transparent"; border { width: 2; color: "#2f9fe8" } }
                    }
                }
            }
        }
    }
}
