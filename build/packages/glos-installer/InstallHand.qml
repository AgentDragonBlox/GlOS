import QtQuick
import GlOS

// Dividing the disk by hand, below the choices on the page about the disk: which parts go, and how much of the room GlOS gets.
// The tube is the whole disk; the edge of the green can be pulled. Nothing happens here, it is carried out at the end.
Item {
    id: page
    readonly property string sub: Plan.hand.twice ? "Erase the GlOS that is there, or choose Replace GlOS." : Plan.hand.room ? "Erase what you don\u2019t need. Pull the edge of the green to set how much GlOS gets." : "GlOS needs 30 GB in one piece. Erase something below to make room."
    readonly property real all: Plan.disk?.size ?? 1
    readonly property var room: Plan.hand.room

    MouseArea {
        id: tube
        width: parent.width; height: 30
        enabled: page.room !== null
        preventStealing: true
        activeFocusOnTab: true
        cursorShape: enabled ? Qt.SizeHorCursor : Qt.ArrowCursor
        Accessible.role: Accessible.Slider
        Accessible.name: "Room for GlOS, " + Plan.gb(Plan.hand.bytes)
        function at(byte: real): real { return byte / page.all * width }
        function pull(x: real): void { // somewhere else on the disk: the free room that is there
            const byte = x / width * page.all, other = Plan.hand.rooms.find(r => byte >= r.from && byte < r.from + r.size);
            if (!pulling && other && other.from !== page.room.from) { Plan.spot = other.from; Plan.want = other.size; return; }
            pulling = true;
            Plan.size(page.room.from + page.room.size - byte);
        }
        property bool pulling: false
        onPressed: mouse => { pulling = false; forceActiveFocus(); pull(mouse.x) }
        onPositionChanged: mouse => { if (pressed && pulling) pull(mouse.x) }
        onWheel: wheel => { const n = Roll.level(wheel); if (n) Plan.size(Plan.hand.bytes + n * 1e9) }
        Keys.onLeftPressed: Plan.size(Plan.hand.bytes + 1e9)
        Keys.onRightPressed: Plan.size(Plan.hand.bytes - 1e9)
        Slab { anchors.fill: parent; high: Tone.night ? "#0a1a2f" : "#cfe2ef"; base: Tone.night ? "#1c3350" : "#eef7fc"; dent: Qt.vector3d(1, 3, 0.32) }
        component Piece: Item { // as much of a full tube as belongs to it, so the ends stay round
            id: piece
            property real from
            property real size
            property bool green: false
            x: tube.at(from); width: Math.max(2, tube.at(size)); height: tube.height
            clip: true
            Slab { x: -piece.x; width: tube.width; height: tube.height; glossy: true; high: piece.green ? "#8ff0cf" : "#8fd3ff"; upper: piece.green ? "#2fc79c" : "#3b9cec"; lower: piece.green ? "#12a47c" : "#1a78d2"; base: piece.green ? "#46dcb0" : "#4fb4f6" }
            Rectangle { visible: !piece.green && piece.x > 1; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, 0.85) }
        }
        Repeater {
            model: Plan.hand.stays
            Piece { required property var modelData; from: modelData.from; size: modelData.size }
        }
        Piece { visible: page.room !== null; green: true; from: page.room ? page.room.from + page.room.size - Plan.hand.bytes : 0; size: Plan.hand.bytes }
        Rectangle {
            anchors { fill: parent; margins: 1 }
            radius: height / 2
            gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.5) } GradientStop { position: 0.4; color: Qt.rgba(1, 1, 1, 0.1) } GradientStop { position: 0.41; color: Qt.rgba(1, 1, 1, 0) } }
        }
        Slab { // the edge, to take hold of
            visible: page.room !== null
            x: page.room ? Math.max(0, Math.min(tube.width - width, tube.at(page.room.from + page.room.size - Plan.hand.bytes) - width / 2)) : 0
            y: -3; width: 14; height: tube.height + 6; radius: 7
            glossy: true
            high: "white"; upper: "#e2f3ff"; lower: "#c5e6fb"; base: "white"
            lit: Qt.vector3d(1, 0, 1)
            drop: Qt.vector3d(2, 6, 0.4)
            Rectangle { visible: tube.activeFocus; anchors { fill: parent; margins: -1.5 } radius: 8.5; color: "transparent"; border { width: 2; color: "#2f9fe8" } }
        }
    }
    Item {
        id: sums
        y: 38
        width: parent.width; height: 20
        PageText { size: 15; strong: true; text: Plan.hand.left >= 1e9 ? "Stays free, " + Plan.gb(Plan.hand.left) : "" }
        PageText { anchors.right: parent.right; size: 15; strong: true; text: page.room ? "GlOS, " + Plan.gb(Plan.hand.bytes) : "" }
    }
    InstallCard {
        y: 62
        width: parent.width; height: parent.height - y
        PageText { visible: list.count === 0; anchors.centerIn: parent; faint: true; size: 14; text: "The disk is empty" }
        ListView {
            id: list
            anchors { fill: parent; margins: 6 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: Plan.hand.rows
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                width: list.width; height: 42
                Rectangle { visible: row.index > 0; x: 10; width: parent.width - 20; height: 1; color: Tone.line }
                PageText { x: 10; y: 3; width: parent.width - 120; wrapMode: Text.NoWrap; elide: Text.ElideRight; size: 15; strong: true; font.strikeout: row.modelData.gone; opacity: row.modelData.gone ? 0.65 : 1; text: row.modelData.name }
                PageText { x: 10; y: 22; width: parent.width - 120; wrapMode: Text.NoWrap; elide: Text.ElideRight; text: Plan.gb(row.modelData.size) + (row.modelData.gone ? ", will be erased" : row.modelData.needed ? ", needed to start what stays" : "") }
                PageButton {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    visible: !row.modelData.needed
                    width: 84; height: 28
                    clear: true
                    name: row.modelData.gone ? "Keep" : "Erase"
                    Accessible.name: name + " " + row.modelData.name
                    onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(row.index, ListView.Contain)
                    onUsed: Plan.flip(row.modelData)
                }
            }
        }
        ScrollMark { view: list }
    }
}
