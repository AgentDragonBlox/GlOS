import GlOS
import QtQuick

// One setting: what it is, what it does, and at the right the thing that changes it.
Item {
    id: row
    property string name
    property string help
    property url picture
    property var app // shows the picture of an app
    property bool bad: false // the help is about something that went wrong
    default property alias control: side.data

    width: parent?.width ?? 0
    height: Math.max(help ? 50 : 42, words.height + 14, side.height + 10)
    Rectangle { visible: row.y > 1; width: parent.width; height: 1; color: Tone.line }
    Image { visible: row.picture.toString() !== ""; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; fillMode: Image.PreserveAspectFit; source: row.picture; sourceSize: Qt.size(52, 52) }
    AppPicture { visible: row.app !== undefined; anchors.verticalCenter: parent.verticalCenter; size: 26; app: row.app; icon: row.app?.icon ?? "" }
    Column {
        id: words
        x: row.picture.toString() !== "" || row.app !== undefined ? 38 : 0
        anchors.verticalCenter: parent.verticalCenter
        width: side.x - x - 12
        PageText { width: parent.width; strong: true; text: row.name; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        PageText { width: parent.width; visible: row.help !== ""; faint: !row.bad; color: row.bad ? Tone.wrong : Tone.faint; text: row.help }
    }
    Row {
        id: side
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 8
    }
}
