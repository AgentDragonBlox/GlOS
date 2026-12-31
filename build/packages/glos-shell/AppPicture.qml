import GlOS
import QtQuick
import Quickshell

// The picture of an app. The calendar shows today's date.
// Our own pictures have room around them for a shadow: 6 parts of 50 on each side.
Item {
    id: picture

    property var app
    property string icon: app?.icon ?? ""
    property real size: 38
    property real sharp: 1 // how much larger it is shown than drawn
    readonly property real dots: Screen.devicePixelRatio * sharp
    readonly property bool folder: !!app?.folder

    width: size; height: size

    Image {
        visible: picture.icon !== ""
        anchors.centerIn: parent
        width: picture.size * 50 / 38; height: width
        source: picture.icon !== "" ? "icons/icon-" + picture.icon + ".png" : ""
        sourceSize: Qt.size(Math.round(width * picture.dots), Math.round(height * picture.dots))
    }
    Image {
        visible: picture.icon === "" && !picture.folder
        anchors.fill: parent
        source: picture.icon === "" && picture.app && !picture.folder ? Apps.picture(picture.app) : ""
        sourceSize: Qt.size(Math.round(width * picture.dots), Math.round(height * picture.dots))
        asynchronous: true
    }
    // A folder: a small pane with its first apps. It has to be told apart on the glass of the bar and on the light panes.
    Slab {
        visible: picture.folder
        anchors { fill: parent; margins: picture.size * -0.02 }
        radius: picture.size * 0.27
        high: Look.black ? Qt.rgba(10 / 255, 12 / 255, 16 / 255, Look.cover(0.24, 0.45)) : Look.blue ? Qt.rgba(110 / 255, 190 / 255, 250 / 255, Look.cover(0.24, 0.45)) : Qt.rgba(1, 1, 1, Look.cover(0.14, 0.40))
        lit: Qt.vector3d(1, 0.8, 0.95); ring: Qt.vector2d(1, 0.5)
        drop: Qt.vector3d(1, picture.size * 0.08, 0.22)
        Loader { active: picture.folder; anchors.centerIn: parent; source: "FolderFace.qml"; onLoaded: { item.size = Qt.binding(() => picture.size * 0.72); item.sharp = Qt.binding(() => picture.sharp); item.inside = Qt.binding(() => picture.app?.inside ?? []) } }
    }
    Text {
        visible: picture.icon === "calendar"
        x: 0; y: picture.size * 0.42
        width: picture.size; height: picture.size * 0.45
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: clock.date.getDate()
        color: "#24384b"
        font { family: "Inter Variable"; pixelSize: Math.max(1, Math.round(picture.size * 0.39)); weight: Font.Bold; letterSpacing: -0.4 }
        SystemClock { id: clock; precision: SystemClock.Hours; enabled: When.ticking && picture.icon === "calendar" }
    }
}
