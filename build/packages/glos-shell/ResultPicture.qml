import GlOS
import QtQuick

// The picture of a search result: an app, a coloured tile for a setting, or a file.
Item {
    id: picture
    property var result
    property real size: 26

    width: size; height: size

    AppPicture {
        visible: picture.result?.app !== undefined
        app: picture.result?.app
        size: picture.size * 0.96
        anchors.centerIn: parent
    }
    Image {
        visible: picture.result?.image !== undefined
        anchors.fill: parent
        source: picture.result?.image ? "icons/" + picture.result.image + ".png" : ""
        sourceSize: Qt.size(Math.round(width * Screen.devicePixelRatio), Math.round(height * Screen.devicePixelRatio))
    }
    Slab {
        visible: picture.result?.tile !== undefined
        anchors { fill: parent; margins: picture.size * 4 / 58 }
        radius: picture.size * 15 / 58
        high: picture.result?.tile ?? "transparent"
        lit: Qt.vector3d(picture.size / 26, picture.size / 26, 0.55)
        ring: Qt.vector2d(picture.size / 40, 0.35)
        drop: Qt.vector3d(1, 3, 0.25)
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.45) }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.08) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.2) }
            }
        }
        Glyph { anchors.centerIn: parent; size: picture.size * 28 / 58; path: picture.result?.path ?? "" }
    }
}
