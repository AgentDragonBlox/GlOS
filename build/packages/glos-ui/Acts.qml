import QtQuick
import QtQuick.Effects

// A menu in an app window. 'acts' are { name, go, tick, key, off, line }: line starts a new group, key is its shortcut.
// Give it the window's content as parent; it covers that, so a press elsewhere closes it.
FocusScope {
    id: menu
    property var acts: []
    property bool open: false
    property int at: -1
    property real least: 196 // how wide it is at the least
    property real widest: 0 // the longest row, measured by its words
    property point want // where it was asked for; it moves in so that all of it fits
    property var was: null // what had the keyboard before
    readonly property var shown: acts.filter(a => a && !a.off)

    function show(list: var, x: real, y: real): void {
        if (!open) was = Window.activeFocusItem;
        widest = 0; acts = list; at = -1; least = 196; open = true;
        const ticked = shown.findIndex(a => a.tick);
        roll.contentY = 0;
        if (list.length > 20 && ticked > 0) at = ticked; // a long list opens at what is chosen
        want = Qt.point(x, y);
        forceActiveFocus();
    }
    function close(): void { if (!open) return; open = false; was?.forceActiveFocus(); }
    onAtChanged: Qt.callLater(follow)
    Timer { id: still; interval: 200 } // a list that moves by itself under the pointer does not count as pointing
    function follow(): void {
        const row = rows.itemAt(at);
        if (row) roll.contentY = Math.max(0, Math.min(roll.contentHeight - roll.height, Math.min(row.y, Math.max(roll.contentY, row.y + row.height - roll.height))));
    }
    function use(act: var): void { close(); act.go(); }

    anchors.fill: parent
    visible: open
    z: 20
    Keys.onPressed: event => {
        const n = shown.length;
        still.restart();
        if (event.key === Qt.Key_Down) at = (at + 1) % n;
        else if (event.key === Qt.Key_Up) at = (Math.max(at, 0) + n - 1) % n;
        else if (event.key === Qt.Key_Escape) close();
        else if (event.text.length === 1 && (event.text.toLowerCase() !== event.text.toUpperCase() || /\d/.test(event.text))) { // the next one that begins with this letter
            const letter = event.text.toLowerCase();
            for (let i = 1; i <= n; ++i) if (shown[(at + i + n) % n].name.toLowerCase().startsWith(letter)) { at = (at + i + n) % n; break; }
        }
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && at >= 0) use(shown[at]);
        event.accepted = true;
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: menu.close(); onWheel: wheel => wheel.accepted = true }
    RectangularShadow { anchors.fill: plate; offset.y: 12; radius: 18; blur: 30; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.34) }
    Rectangle {
        id: plate
        x: Math.max(8, Math.min(menu.width - width - 8, menu.want.x)); y: Math.max(8, Math.min(menu.height - height - 8, menu.want.y))
        width: Math.max(menu.least, menu.widest + 12); height: Math.min(list.height + 12, menu.height - 16)
        radius: 18
        color: Look.black || (Look.night && Tone.clear) ? (Look.night ? "#f51b1e26" : "#f7f1f4f7") : Look.night ? "#f5102a4a" : "#f7eff9ff"
        border { width: 1; color: Look.night ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.9) }
        MouseArea { anchors.fill: parent }
        Flickable {
            id: roll
            x: 6; y: 6
            width: parent.width - 12; height: parent.height - 12
            contentHeight: list.height
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            clip: interactive
        Column {
            id: list
            width: roll.width
            Repeater {
                id: rows
                model: menu.shown
                Item {
                    id: slot
                    required property var modelData
                    required property int index
                    readonly property bool gap: (modelData.line ?? false) && index > 0
                    readonly property real words: row.implicitWidth
                    onWordsChanged: menu.widest = Math.max(menu.widest, words)
                    Component.onCompleted: menu.widest = Math.max(menu.widest, words)
                    width: list.width; height: 32 + (gap ? 9 : 0)
                    Rectangle { visible: slot.gap; x: 12; y: 4; width: parent.width - 24; height: 1; color: Tone.line }
                    Press {
                        id: row
                        name: slot.modelData.name
                        implicitWidth: label.implicitWidth + 24 + (key.text ? key.implicitWidth + 28 : 28)
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 32
                        activeFocusOnTab: false
                        Accessible.role: Accessible.MenuItem
                        onLitChanged: if (lit && !still.running) menu.at = slot.index
                        onUsed: menu.use(slot.modelData)
                        Rectangle { anchors.fill: parent; radius: 12; color: Tone.under; visible: menu.at === slot.index }
                        PageText { id: label; x: 12; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.NoWrap; text: row.name; font.weight: Font.Medium }
                        PageText { id: key; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } wrapMode: Text.NoWrap; faint: true; text: slot.modelData.key ?? ""; visible: text !== "" && !tick.visible }
                        Glyph { id: tick; visible: slot.modelData.tick ?? false; anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } size: 15; thick: 3; color: Tone.ink; path: Icons.tick }
                    }
                }
            }
        }
        }
        ScrollMark { view: roll }
    }
}
