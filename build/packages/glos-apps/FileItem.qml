import GlOS
import QtQuick

// One file or folder, as an icon or as a line in a list.
Item {
    id: item
    required property int index
    required property string name
    required property string path
    required property bool folder
    required property string size
    required property var time
    required property string kind
    required property string picture
    required property bool faded
    required property bool picked
    required property string where
    required property bool photo

    property bool line: false
    property bool slim: false
    property bool roomy: false // the columns share the width, with the day of the last change among them
    property string changed
    property bool here: false // where the keyboard is
    property bool over: false // the pointer is on it
    property bool target: false // something would drop into it
    property bool cut: false
    property bool naming: false
    property string amount
    signal named(string to)
    signal unnamed

    readonly property bool grey: Look.black
    opacity: faded ? 0.55 : 1

    Rectangle {
        anchors { fill: parent; leftMargin: item.line ? 0 : 2; rightMargin: item.line ? 0 : 2; topMargin: item.line ? 0 : 2; bottomMargin: item.line ? 0 : 2 }
        visible: item.picked || item.over || item.target || item.here
        radius: item.line ? 10 : 12
        color: !item.picked ? (item.over || item.target ? Tone.under : "transparent") : Tone.night ? (item.grey || Tone.clear ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(80 / 255, 170 / 255, 240 / 255, 0.26)) : "white"
        gradient: item.picked && !Tone.night ? glow : null
        Gradient {
            id: glow
            GradientStop { position: 0; color: item.grey ? "#eef2f5" : "#eaf7ff" }
            GradientStop { position: 1; color: item.grey ? "#d5dde4" : "#cdeafb" }
        }
        border { width: item.target ? 2 : item.picked || item.here ? 1 : 0; color: item.target ? "#2f9fe8" : item.grey ? Qt.rgba(130 / 255, 150 / 255, 168 / 255, 0.5) : Qt.rgba(95 / 255, 182 / 255, 232 / 255, Tone.night ? 0.5 : 0.75) }
    }
    FileArt {
        id: art
        x: item.line ? 9 : (parent.width - width) / 2; y: item.line ? (parent.height - height) / 2 : 6
        width: item.line ? 28 : 72; height: item.line ? 26 : 68
        picture: item.picture; path: item.path; photo: item.photo; cut: item.cut
    }
    PageText {
        id: label
        visible: !item.naming
        x: item.line ? 47 : 6; y: item.line ? 0 : 77
        width: item.line ? (item.slim ? parent.width - 143 : item.roomy ? parent.width * 0.46 - 47 : parent.width - 47 - 12 - 214) - 8 : parent.width - 12
        height: item.line ? parent.height : 32 * Tone.text
        verticalAlignment: item.line ? Text.AlignVCenter : Text.AlignTop
        horizontalAlignment: item.line ? Text.AlignLeft : Text.AlignHCenter
        font.weight: Font.Medium
        lineHeight: 0.96
        maximumLineCount: item.line ? 1 : 2
        wrapMode: item.line ? Text.NoWrap : Text.Wrap
        elide: item.line ? Text.ElideMiddle : Text.ElideRight
        text: item.name + (item.where && item.line ? "   in " + item.where : "")
    }
    Rectangle {
        visible: item.naming
        x: item.line ? 41 : 4; y: item.line ? 4 : 75
        width: item.line ? Math.min(300, parent.width - 60) : parent.width - 8; height: item.line ? parent.height - 8 : 24
        radius: 7
        color: Tone.night ? "#0d1a2b" : "white"
        border { width: 1.5; color: "#2f97e4" }
        TextInput {
            id: input
            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            selectByMouse: true
            color: Tone.ink
            selectionColor: "#2f97e4"
            selectedTextColor: "white"
            font: label.font
            property bool done: false
            function finish(): void { if (done) return; done = true; text !== item.name && text.trim() ? item.named(text.trim()) : item.unnamed(); }
            onVisibleChanged: if (visible) {
                done = false; text = item.name; forceActiveFocus();
                const dot = item.folder ? -1 : text.lastIndexOf(".");
                select(0, dot > 0 ? dot : text.length); // the ending stays as it is unless you mean it
            }
            onActiveFocusChanged: if (!activeFocus && item.naming) finish()
            Keys.onPressed: event => { event.accepted = event.key !== Qt.Key_Tab && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Escape].includes(event.key); if (event.key === Qt.Key_Escape) { done = true; item.unnamed(); } else if (event.accepted) finish(); }
        }
    }
    PageText { visible: item.line && item.roomy; x: parent.width * 0.46; width: parent.width * 0.21; height: parent.height; verticalAlignment: Text.AlignVCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; text: item.changed }
    PageText { visible: item.line && !item.slim; x: item.roomy ? parent.width * 0.68 : parent.width - 226; width: item.roomy ? parent.width * 0.19 : 124; height: parent.height; verticalAlignment: Text.AlignVCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; text: item.kind }
    PageText { visible: item.line; x: item.roomy ? parent.width * 0.88 : parent.width - 96; width: item.roomy ? parent.width * 0.12 - 8 : 84; height: parent.height; verticalAlignment: Text.AlignVCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; text: item.folder ? item.amount : item.size }
}
