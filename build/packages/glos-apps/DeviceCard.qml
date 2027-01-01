import GlOS
import QtQuick

// The printer or scanner that is used, and how it is. A press shows the others.
Press {
    id: which
    property string says
    property string how
    property bool bad: false
    property string picture
    implicitHeight: 58
    name: says
    Rectangle { anchors.fill: parent; radius: 12; color: Tone.night ? Qt.rgba(1, 1, 1, which.enabled && which.lit ? 0.16 : 0.10) : Qt.rgba(1, 1, 1, which.enabled && which.lit ? 0.72 : 0.52) }
    Rectangle { anchors { fill: parent; margins: -1.5 } radius: 13.5; color: "transparent"; border { width: 2; color: "#4aa8ee" } visible: which.activeFocus }
    Image { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 38; height: 38; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(96, 96); source: "file:///usr/share/glos/shell/icons/" + which.picture + ".png" }
    Column {
        anchors { left: parent.left; leftMargin: 58; right: parent.right; rightMargin: which.enabled ? 32 : 10; verticalCenter: parent.verticalCenter }
        PageText { width: parent.width; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap; text: which.says }
        PageText { visible: text !== ""; width: parent.width; elide: Text.ElideRight; wrapMode: Text.NoWrap; color: which.bad ? Tone.wrong : Tone.faint; text: which.how }
    }
    Glyph { visible: which.enabled; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } path: Icons.down; size: 13; color: Tone.faint }
}
