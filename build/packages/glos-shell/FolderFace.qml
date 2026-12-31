import GlOS
import QtQuick

// The first apps of a folder, two by two. With more than four, the last place holds four small ones.
Item {
    id: face

    property var inside: []
    property real size: 38 // of the whole square
    property real gap: size * 0.114
    property real sharp: 1 // how much larger it is shown than drawn
    readonly property real cell: (size - gap) / 2
    readonly property bool more: inside.length > 4

    width: size; height: size
    Repeater {
        model: Math.min(face.inside.length, face.more ? 3 : 4)
        AppPicture {
            required property int index
            x: index % 2 * (face.cell + face.gap); y: Math.floor(index / 2) * (face.cell + face.gap)
            size: face.cell; sharp: face.sharp
            app: face.inside[index]
        }
    }
    Repeater {
        model: face.more ? Math.min(4, face.inside.length - 3) : 0
        AppPicture {
            required property int index
            readonly property real room: face.cell * 0.1
            x: face.cell + face.gap + index % 2 * (size + room); y: face.cell + face.gap + Math.floor(index / 2) * (size + room)
            size: (face.cell - room) / 2; sharp: face.sharp
            app: face.inside[index + 3]
        }
    }
}
