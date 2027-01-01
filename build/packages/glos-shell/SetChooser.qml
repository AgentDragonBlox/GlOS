import GlOS
import QtQuick

// A list to pick one thing from, laid over the page. 'rows' are { name, note, value }, or pictures when 'photos' is set.
Rectangle {
    id: chooser
    property string title
    property string none
    property var rows: []
    property var value
    property bool photos: false
    property bool open: false
    readonly property var shown: { const w = filter.text.trim().toLowerCase(); return w ? rows.filter(r => r.name.toLowerCase().includes(w)) : rows; }
    signal picked(var value)

    parent: page
    property Item page
    anchors.fill: parent
    visible: open
    z: 5
    color: Tone.night ? (Look.black || Tone.clear ? "#14171d" : "#0c1c31") : "#fbfeff"
    radius: 13
    onOpenChanged: { filter.text = ""; if (open && filter.visible) filter.input.forceActiveFocus(); }
    MouseArea { anchors.fill: parent; onWheel: wheel => wheel.accepted = true }
    BackButton { x: 16; y: 14; scale: 0.88; onUsed: chooser.open = false }
    PageText { x: 60; y: 14; height: 34; verticalAlignment: Text.AlignVCenter; size: 17; strong: true; text: chooser.title }
    Field { id: filter; visible: !chooser.photos && chooser.rows.length > 12; onPage: true; anchors { right: parent.right; rightMargin: 20 } y: 16; width: Math.min(220, parent.width - 250); hint: "Search"; onEscaped: chooser.open = false; onAccepted: if (chooser.shown.length) { chooser.picked(chooser.shown[0].value); chooser.open = false; } }
    PageText { visible: chooser.shown.length === 0; anchors.centerIn: parent; width: parent.width - 80; horizontalAlignment: Text.AlignHCenter; faint: true; text: chooser.none }
    ListView {
        id: list
        visible: !chooser.photos
        anchors { fill: parent; topMargin: 58; leftMargin: 14; rightMargin: 14; bottomMargin: 10 }
        clip: true
        model: visible ? chooser.shown : []
        boundsBehavior: Flickable.StopAtBounds
        delegate: Press {
            id: line
            required property var modelData
            name: modelData.name
            width: ListView.view.width; height: 38
            onUsed: { chooser.picked(modelData.value); chooser.open = false; }
            Rectangle { anchors.fill: parent; radius: 10; color: Tone.under; visible: line.lit }
            PageText { x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60; wrapMode: Text.NoWrap; elide: Text.ElideRight; strong: line.modelData.value === chooser.value; text: line.name + (line.modelData.note ? "   " + line.modelData.note : "") }
            Glyph { visible: line.modelData.value === chooser.value; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } color: "#2f9fe8"; thick: 3; path: Icons.tick }
        }
    }
    ScrollMark { visible: !chooser.photos && share < 0.999; view: list; anchors.top: undefined; transform: Translate { y: 58 } }
    GridView {
        id: photoGrid
        visible: chooser.photos
        anchors { fill: parent; topMargin: 58; leftMargin: 16; rightMargin: 12; bottomMargin: 10 }
        clip: true
        readonly property int columns: Math.max(2, Math.round(width / 190))
        cellWidth: width / columns; cellHeight: cellWidth * 0.62
        model: visible ? chooser.rows : []
        boundsBehavior: Flickable.StopAtBounds
        delegate: Press {
            id: photo
            required property var modelData
            name: modelData.name
            width: GridView.view.cellWidth; height: GridView.view.cellHeight
            onUsed: { chooser.picked(modelData.value); chooser.open = false; }
            SetPicture { anchors { fill: parent; margins: 5 } source: photo.modelData.show; chosen: photo.modelData.value === chooser.value || photo.lit; label: photo.modelData.label ?? "" }
        }
    }
}
