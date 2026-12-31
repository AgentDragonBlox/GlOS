import GlOS
import QtQuick
import Quickshell

// One message: its picture, title and words, and the buttons it brings.
Item {
    id: card

    property var notice
    // Its app, when we know what that looks like. Otherwise a bell.
    readonly property var app: notice?.appId ? Apps.of(notice.appId) : null
    readonly property string glyph: notice?.glyph || (notice?.icon || notice?.picture || app?.icon || app?.theme ? "" : "bell")
    readonly property real tall: Math.max(60 + shot, words.y + (words.visible ? words.height : 0) + (buttons.visible ? 40 : 0) + 12)
    readonly property real shot: notice?.shot ? Notices.pictureTall(notice.wide) + 6 : 0 // a picture of the screen lies above the words
    signal closed

    width: 324; height: tall

    Image {
        visible: card.shot > 0
        x: 8; y: 8
        width: card.width - 16; height: card.shot - 6
        source: card.notice?.shot ?? ""
        sourceSize: Qt.size(width * 1.5, height * 1.5)
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }
    Item {
        id: picture
        x: 14; y: 14 + card.shot
        width: 34; height: 34
        AppPicture {
            anchors.centerIn: parent
            visible: card.glyph === "" && !photo.visible
            size: 32
            icon: card.notice?.icon || (app?.icon ?? "")
            app: card.app
        }
        Image {
            id: photo
            visible: (card.notice?.picture ?? "") !== ""
            anchors.fill: parent
            source: card.notice?.picture ?? ""
            sourceSize: Qt.size(68, 68)
            fillMode: Image.PreserveAspectFit
        }
        Disc { anchors.centerIn: parent; visible: card.glyph !== ""; on: true; path: Icons[card.glyph] ?? "" }
    }

    component Line: Words {
        size: 13.5
        weight: Font.DemiBold
        lines: 1
        height: implicitHeight
        elide: Text.ElideRight
    }
    Line { id: title; x: 60; y: 12 + card.shot; width: card.width - 96; text: card.notice?.title ?? "" }
    Line { id: words; visible: text !== ""; x: 60; y: title.y + title.height + 2; width: card.width - 78; size: 12.5; weight: Font.Normal; lines: 3; text: card.notice?.text ?? "" }

    Press {
        anchors.fill: parent
        name: (card.notice?.title ?? "") + ". " + (card.notice?.text ?? "")
        onUsed: Notices.use(card.notice)
    }
    Row {
        id: buttons
        visible: (card.notice?.actions.length ?? 0) > 0
        x: 60; y: words.y + (words.visible ? words.height : 0) + 8
        spacing: 8
        Repeater {
            model: card.notice?.actions ?? []
            Press {
                id: act
                required property var modelData
                width: Math.min(120, word.implicitWidth + 28); height: 30
                name: modelData.text
                onUsed: { modelData.invoke(); Notices.drop(card.notice) }
                Slab { anchors.fill: parent; high: Qt.rgba(1, 1, 1, act.lit ? 0.24 : 0.12); lit: Qt.vector3d(1, 0.7, 0.60); ring: Qt.vector2d(0.8, 0.22) }
                Ink { id: word; anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; size: 12.5; color: "white"; text: act.name }
            }
        }
    }
    Press {
        id: shut
        x: card.width - 34; y: 8 + card.shot
        width: 26; height: 26
        name: "Dismiss"
        onUsed: card.closed()
        Rectangle { anchors.fill: parent; radius: 13; color: Qt.rgba(1, 1, 1, shut.lit ? 0.2 : 0) }
        Glyph { anchors.centerIn: parent; size: 11; thick: 3.4; path: Icons.cross }
    }
}
