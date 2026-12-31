import GlOS
import QtQuick
import Quickshell
import Quickshell.Wayland

// The day or night picture behind everything, on every screen. The main one has the desktop's icons on it.
Variants {
model: Quickshell.screens
PanelWindow {
    id: wall
    required property var modelData
    readonly property bool main: modelData === Desk.home
    screen: modelData
    readonly property string own: Settings.all.wallpaper ? Settings.file(Settings.all.wallpaper) : ""
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "glos-wallpaper"
    color: "black"

    Image {
        anchors.fill: parent
        source: wall.own || "day.jpg"
        fillMode: Image.PreserveAspectCrop
    }
    Image {
        anchors.fill: parent
        source: "night.jpg"
        fillMode: Image.PreserveAspectCrop
        opacity: Look.night && !wall.own ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }
    Loader { anchors.fill: parent; active: wall.main; sourceComponent: Item { DesktopIcons { anchors.fill: parent } GadgetHands {} } }
    MouseArea {
        anchors.fill: parent
        visible: !wall.main
        acceptedButtons: Qt.RightButton
        onClicked: mouse => Desk.askAt(mouse.x, mouse.y, "", null, wall.modelData)
    }
}
}
