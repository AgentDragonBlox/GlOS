import GlOS
import QtQuick

// The picture of a file: a small print for photos, films and PDF documents, a drawing for everything else.
Item {
    id: art
    property string picture
    property string path
    property bool photo: false
    property bool cut: false
    property bool patient: false // shows nothing rather than a drawing while a photo loads
    opacity: cut ? 0.45 : 1
    readonly property bool film: picture === "file-film"
    readonly property bool windows: picture.startsWith("file-") && /\.(exe|msi)$/i.test(path)
    readonly property bool link: path.endsWith(".desktop") || windows // a shortcut has the picture of its app, and a Windows app its own
    readonly property bool still: !photo && path !== "" && (film || picture === "file-pdf")
    readonly property bool framed: (photo || still) && shot.status === Image.Ready
    Image {
        anchors.fill: parent
        visible: !art.framed && !(art.patient && shot.status === Image.Loading)
        fillMode: Image.PreserveAspectFit
        source: art.link ? "image://app/" + encodeURIComponent(art.path) : art.picture ? "file:///usr/share/glos/shell/icons/pic-" + art.picture + ".png" : ""
        sourceSize: Qt.size(256, 256)
        asynchronous: art.windows // the file can be on a slow stick
        mipmap: true
    }
    Rectangle {
        visible: art.framed
        anchors.centerIn: parent
        readonly property real edge: Math.max(1.5, art.width / 24)
        width: shot.paintedWidth + 2 * edge; height: shot.paintedHeight + 2 * edge
        radius: edge
        color: "white"
        border { width: 0.8; color: Qt.rgba(90 / 255, 130 / 255, 165 / 255, 0.75) }
    }
    Image {
        id: shot
        anchors { fill: parent; margins: art.width * 0.075 }
        asynchronous: true
        autoTransform: true
        fillMode: Image.PreserveAspectFit
        source: art.photo ? Mover.uris([art.path]).trim() : art.still ? "image://still/" + encodeURIComponent(art.path) : ""
        sourceSize: Qt.size(Math.max(64, width * 1.5), Math.max(64, height * 1.5))
        mipmap: true
    }
    Rectangle { // a film can be played
        visible: art.framed && art.film
        anchors.centerIn: parent
        width: Math.max(12, Math.min(56, art.width * 0.32)); height: width; radius: width / 2
        color: "#8c0a1622"
        border { width: 1; color: "#b0ffffff" }
        Glyph { anchors { centerIn: parent; horizontalCenterOffset: parent.width * 0.05 } size: parent.width * 0.5; thick: 2; color: "white"; path: Icons.play }
    }
}
