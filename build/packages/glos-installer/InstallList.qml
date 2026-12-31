import QtQuick
import GlOS

// A long list to pick one thing from, with a field that finds it. 'rows' are { value, name, note }.
Column {
    id: picker
    property string title
    property string hint
    property var rows: []
    property var value
    property real room: 200
    property Component instead: null // shown in place of the list until somebody types
    function clear(): void { find.text = "" }
    readonly property string asked: find.text.trim().toLowerCase()
    function rank(row: var): int { // the country somebody typed comes before a city that only sounds like it
        const name = row.name.toLowerCase(), land = (row.land ?? "").toLowerCase();
        return land === asked || name === asked ? 0 : name.startsWith(asked) ? 1 : land.startsWith(asked) ? 2 : (name + " " + land).includes(asked) ? 3 : 9;
    }
    readonly property var shown: !asked ? rows : rows.map(r => ({ row: r, rank: rank(r) })).filter(r => r.rank < 9).sort((a, b) => a.rank - b.rank).map(r => r.row)
    readonly property Item field: find.input
    signal picked(var value)
    function show(): void { const i = rows.findIndex(r => r.value === value); if (i >= 0 && !asked) list.positionViewAtIndex(i, ListView.Center) }
    onRowsChanged: Qt.callLater(show)
    spacing: 8

    PageText { size: 15; strong: true; text: picker.title }
    Field { id: find; width: parent.width; height: 32; onPage: true; hint: picker.hint; onAccepted: if (picker.asked && picker.shown.length) picker.picked(picker.shown[0].value); onEscaped: text = "" }
    Rectangle {
        width: parent.width; height: picker.room
        visible: !picker.instead || picker.asked !== ""
        radius: 14
        color: Plan.card
        ListView {
            id: list
            anchors { fill: parent; margins: 5 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: picker.shown
            delegate: Press {
                id: row
                required property var modelData
                readonly property bool on: picker.value === modelData.value
                name: modelData.name
                width: list.width; height: 34
                activeFocusOnTab: on || (picker.value === "" && ListView.isCurrentItem)
                Accessible.role: Accessible.RadioButton
                Accessible.checked: on
                onUsed: picker.picked(modelData.value)
                Rectangle { anchors.fill: parent; radius: 10; visible: row.on || row.lit; color: row.on ? (Tone.night ? Plan.picked : "#cfeafc") : Tone.under; border { width: row.on ? 1 : 0; color: "#6fc0ee" } }
                PageText { x: 11; width: parent.width - note.width - 30; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; size: 14; text: row.name }
                PageText { id: note; anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } width: Math.min(implicitWidth, 150); wrapMode: Text.NoWrap; elide: Text.ElideRight; faint: true; text: row.modelData.note }
            }
        }
        ScrollMark { view: list }
        PageText { visible: picker.asked !== "" && picker.shown.length === 0; anchors.centerIn: parent; faint: true; text: "Nothing by that name" }
    }
    Loader { width: parent.width; height: picker.room; active: picker.instead !== null; visible: active && picker.asked === ""; sourceComponent: picker.instead }
}
