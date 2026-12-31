import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// Search: results on the light panel, and more about the chosen one on the glass beside it. Clear glass like the taskbar, so the words are white.
MenuWindow {
    id: menu

    readonly property bool full: field.text.trim() !== ""
    // Every result knows its place in the list, since the list hands out copies of them.
    readonly property var groups: {
        const found = Finder.find(Finder.settled);
        let i = 0;
        for (const g of found) for (const r of g.rows) r.place = i++;
        return found;
    }
    readonly property var web: ({ group: "Web", place: groups.reduce((n, g) => n + g.rows.length, 0), name: "Search the web for \u201c" + (field.text.trim().length > 22 ? field.text.trim().slice(0, 21) + "\u2026" : field.text.trim()) + "\u201d", note: "Firefox", kind: "Opens in Firefox", app: Apps.named("Firefox"), facts: [], verb: "Search the web",
        go: () => { Apps.note(Apps.named("Firefox")); Quickshell.execDetached(["firefox", "--search", field.text.trim()]); } })
    readonly property var flat: [].concat(...groups.map(g => g.rows), web)
    property int aim: 0
    readonly property var chosen: flat[Math.min(aim, flat.length - 1)]

    function use(result: var): void {
        result.go();
        if (!result.stay && Desk.open === "find") Desk.close();
    }

    name: "find"
    anchors.top: true
    margins.top: 78
    implicitWidth: 756; implicitHeight: full ? 555 : 138
    firstFocus: field
    Component.onCompleted: Desk.search = menu
    onVisibleChanged: if (visible) { field.text = menu.led ? Desk.line.text : Desk.wanted; field.cursorPosition = field.text.length; field.cursorVisible = true; aim = 0; Finder.look(); }

    Connections {
        target: Desk
        function onLineChanged() {
            const line = Desk.line;
            if (!menu.led || !menu.visible) return;
            if (field.text !== line.text) field.text = line.text;
            if (field.cursorPosition !== line.at || field.selectedText.length !== Math.abs(line.at - line.anchor)) field.select(line.anchor, line.at);
            field.cursorVisible = true;
        }
        function onPressed(key) {
            const step = key === Qt.Key_Down ? 1 : key === Qt.Key_Up ? -1 : 0;
            if (step) menu.aim = (menu.aim + step + menu.flat.length) % menu.flat.length;
            else if ((key === Qt.Key_Return || key === Qt.Key_Enter) && menu.full) menu.use(menu.chosen);
        }
    }

    // Dark on the bright row that is chosen, white on the glass.
    component Say: Item {
        id: say
        property string text
        property real size: 14
        property bool light: false
        property bool on: false
        implicitWidth: Math.max(dark.implicitWidth, white.implicitWidth)
        Ink { id: dark; visible: say.on; width: parent.width; height: parent.height; text: say.text; size: say.size; color: say.light ? "#2c4d6b" : "#04203a"; font.weight: say.light ? Font.Normal : Font.Medium; elide: Text.ElideRight }
        Words { id: white; lines: 1; visible: !say.on; width: parent.width; height: parent.height; text: say.text; size: say.size; weight: say.light ? Font.Normal : Font.Medium; elide: Text.ElideRight }
    }

    component ResultRow: Press {
        id: row
        property var result
        readonly property bool big: result.place === 0 && result.group !== "Web"
        readonly property bool on: result.place === menu.chosen.place

        width: 382; height: big ? 52 : 34
        name: result.name
        activeFocusOnTab: false
        Accessible.role: Accessible.ListItem
        // Only a real move of the mouse chooses, not rows moving under it.
        property point last
        onEntered: last = mapToItem(null, mouseX, mouseY)
        onPositionChanged: mouse => { const p = mapToItem(null, mouse.x, mouse.y); if (p.x !== last.x || p.y !== last.y) menu.aim = result.place }
        onUsed: menu.use(result)

        Slab {
            anchors.fill: parent
            visible: row.on
            radius: 13
            high: Qt.rgba(1, 1, 1, 0.92); base: Qt.rgba(178 / 255, 224 / 255, 251 / 255, 0.82)
            lit: Qt.vector3d(1.5, 0.5, 0.7)
            Rectangle { anchors.fill: parent; radius: 13; color: "transparent"; border { width: 1; color: Qt.rgba(90 / 255, 175 / 255, 230 / 255, 0.6) } }
        }
        ResultPicture { x: 10; anchors.verticalCenter: parent.verticalCenter; size: row.big ? 40 : 26; result: row.result }
        Say {
            on: row.on
            x: 10 + (row.big ? 52 : 37)
            width: parent.width - x - note.width - 22; height: parent.height
            text: row.result.name
        }
        Say { id: note; on: row.on; anchors { right: parent.right; rightMargin: 10 } height: parent.height; size: 12.5; light: true; text: row.big && row.result.group !== "Files" ? row.result.note || row.result.kind : row.result.note }
    }

    Item {
        x: 38; y: 38
        width: 680; height: menu.full ? 479 : 62

        Sheet { anchors.fill: parent; radius: 30 }

        Slab {
            x: 8; y: 8
            width: 664; height: 46
            high: Qt.rgba(1, 1, 1, 0.16); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.26)
            Glyph { x: 17; y: 13; size: 20; thick: 2.4; path: Icons.lens }
            TextInput {
                id: field
                x: 49; width: 664 - 95; height: 46
                verticalAlignment: TextInput.AlignVCenter
                focus: true
                clip: true
                selectByMouse: true
                color: "white"
                selectionColor: "#2f8fe0"; selectedTextColor: "white"
                font { family: "Inter Variable"; pixelSize: 18; weight: Font.Medium }
                Accessible.name: "Search apps, files and settings"
                onTextChanged: { menu.aim = 0; Finder.ask(text); if (menu.led && text !== Desk.line.text) Desk.edited({ text: text, anchor: text.length, at: text.length }); }
                // A click or a sweep of the mouse in the line, while the start menu has the keyboard.
                TapHandler { acceptedButtons: Qt.LeftButton; enabled: menu.led; gesturePolicy: TapHandler.DragThreshold; onPressedChanged: if (!pressed) Qt.callLater(field.pass) }
                function pass(): void { if (menu.led) Desk.edited({ text: text, anchor: !selectedText ? cursorPosition : cursorPosition === selectionStart ? selectionEnd : selectionStart, at: cursorPosition }) }
                Keys.onUpPressed: menu.aim = (menu.aim + menu.flat.length - 1) % menu.flat.length
                Keys.onDownPressed: menu.aim = (menu.aim + 1) % menu.flat.length
                Keys.onReturnPressed: if (menu.full) menu.use(menu.chosen)
                Keys.onEnterPressed: if (menu.full) menu.use(menu.chosen)
                Keys.onEscapePressed: menu.full ? text = "" : Desk.close()
                Words { visible: !field.text; height: parent.height; opacity: 0.85; text: "Search apps, files and settings"; size: 18; weight: Font.Normal }
            }
            Press {
                id: clear
                visible: menu.full
                x: 628; y: 10
                width: 26; height: 26
                name: "Clear search"
                onUsed: { field.text = ""; field.forceActiveFocus() }
                Rectangle { anchors.fill: parent; radius: 13; color: Qt.rgba(1, 1, 1, clear.lit ? 0.2 : 0) }
                Glyph { anchors.centerIn: parent; size: 11; thick: 3.4; path: Icons.cross }
            }
        }

        Pane {
            visible: menu.full
            x: 8; y: 62
            width: 394; height: 409
            radius: 22

            Column {
                x: 6; y: 6
                Repeater {
                    model: menu.full ? menu.groups : []
                    Column {
                        id: group
                        required property var modelData
                        Words { x: 10; height: 26; size: 12.5; weight: Font.DemiBold; opacity: 0.9; text: group.modelData.title }
                        Repeater {
                            model: group.modelData.rows
                            ResultRow { required property var modelData; result: modelData }
                        }
                    }
                }
            }
            Column {
                visible: menu.groups.length === 0
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -18 }
                spacing: 4
                Words { anchors.horizontalCenter: parent.horizontalCenter; size: 16; weight: Font.DemiBold; text: "Nothing here matches that" }
                Words { anchors.horizontalCenter: parent.horizontalCenter; weight: Font.Normal; text: "Check the spelling, or look on the web." }
            }
            Rule { x: 6; y: 362; width: 382 }
            ResultRow { x: 6; y: 369; result: menu.web }
        }

        Item {
            visible: menu.full
            x: 410; y: 62
            width: 262; height: 409

            Item {
                id: portrait
                x: 87; y: 26
                width: 88; height: 88
                ResultPicture { size: 88; result: menu.chosen }
            }
            Words {
                id: title
                x: 14; y: 128
                width: 234; height: Math.min(54, implicitHeight)
                align: Text.AlignHCenter; lines: 2; elide: Text.ElideRight
                size: menu.chosen.note === "Answer" ? 30 : menu.chosen.name.length > 24 ? 15 : 18; weight: Font.DemiBold
                text: menu.chosen.name
            }
            Words { id: kind; x: 14; y: title.y + title.height + 2; width: 234; align: Text.AlignHCenter; size: 13; weight: Font.Normal; text: menu.chosen.kind; elide: Text.ElideRight }
            Column {
                x: 14; y: kind.y + kind.height + 18
                width: 234
                Repeater {
                    model: menu.chosen.facts
                    Item {
                        id: fact
                        required property var modelData
                        width: 234; height: 33
                        Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.28) }
                        Words { id: label; x: 4; height: 33; size: 13; weight: Font.Normal; text: fact.modelData[0] }
                        Words { x: label.width + 18; width: 230 - x; height: 33; align: Text.AlignRight; size: 13; weight: Font.DemiBold; text: fact.modelData[1]; elide: Text.ElideRight }
                    }
                }
            }
            BlueButton {
                x: 14; y: parent.height - 8 - 38 - (other.visible ? 46 : 0)
                width: 234
                name: menu.chosen.verb
                onUsed: menu.use(menu.chosen)
            }
            Press {
                id: other
                visible: (menu.chosen.second ?? "") !== ""
                x: 14; y: parent.height - 46
                width: 234; height: 38
                name: menu.chosen.second ?? ""
                onUsed: menu.chosen.alt()
                Slab { anchors.fill: parent; high: Qt.rgba(1, 1, 1, other.lit ? 0.2 : 0.1); lit: Qt.vector3d(1, 0.7, 0.60); ring: Qt.vector2d(0.8, 0.22) }
                Words { anchors.fill: parent; align: Text.AlignHCenter; text: other.name }
            }
        }
    }
}
