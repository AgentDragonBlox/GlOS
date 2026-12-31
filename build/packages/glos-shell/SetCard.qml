import GlOS
import QtQuick

// A picture with a name and a word under it, to pick or press.
Press {
    id: card
    property string kind // a drawn picture: laptop, phones, mouse ...
    property string under
    property bool chosen: false
    height: 116
    Rectangle { anchors.fill: parent; radius: 13; color: Tone.card; border { width: card.chosen ? 2 : 0; color: "#2f9fe8" } }
    Rectangle { anchors.fill: parent; radius: 13; visible: card.lit && !card.chosen; color: Tone.under; opacity: 0.7 }
    Column {
        anchors.centerIn: parent
        width: parent.width - 16
        Image { anchors.horizontalCenter: parent.horizontalCenter; width: 60; height: 56; source: "icons/set-" + card.kind + ".png"; sourceSize: Qt.size(160, 150) }
        Item { width: 1; height: 5 }
        PageText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; strong: true; text: card.name }
        PageText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; faint: true; text: card.under }
    }
}
