import QtQuick

// A field to type in, sunk into the glass of a window.
Item {
    id: field
    property alias text: input.text
    property alias input: input
    property string hint
    property string path: Icons.lens
    property bool secret: false
    property bool onPage: false // on a page rather than on the glass
    property bool clear: false // on a page: glass, instead of white
    signal typed
    signal accepted
    signal escaped

    implicitWidth: 262; implicitHeight: 30
    Slab {
        anchors.fill: parent
        radius: height / 2
        high: field.onPage ? (Tone.night ? Tone.well : field.clear ? Qt.rgba(1, 1, 1, 0.44) : "white") : Tone.field
        lit: Qt.vector3d(0, 1, field.clear ? (Tone.night ? 0.22 : 0.9) : 0)
        dent: Qt.vector3d(1, 3, field.onPage ? 0.28 : 0.22)
    }
    Rectangle { anchors { fill: parent; margins: -2 } radius: height / 2; color: "transparent"; border { width: 2; color: "#2f97e4" } visible: input.activeFocus }
    Glyph { id: sign; visible: field.path !== ""; x: 11; anchors.verticalCenter: parent.verticalCenter; size: 15; color: field.onPage ? Tone.faint : Tone.glassInk; path: field.path }
    Text {
        anchors.fill: input
        visible: input.text === ""
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: field.hint
        color: field.onPage ? Tone.faint : Tone.glassInk
        opacity: 0.85
        font: input.font
    }
    MouseArea { visible: field.path !== ""; width: 33; height: parent.height; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() } // on the picture too
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: field.path ? 33 : 14; rightMargin: 12 }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        selectByMouse: true
        activeFocusOnTab: true
        color: field.onPage ? Tone.ink : Tone.glassInk
        selectionColor: "#2f97e4"
        selectedTextColor: "white"
        echoMode: field.secret ? TextInput.Password : TextInput.Normal
        font { family: "Inter Variable"; pointSize: 9.75; weight: Font.Normal }
        Accessible.name: field.hint
        onTextEdited: field.typed()
        onAccepted: field.accepted()
        Keys.onEscapePressed: field.escaped()
    }
}
