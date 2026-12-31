import GlOS
import QtQuick
import Quickshell
import Quickshell.Wayland

// For people who do not hear a message arrive: the edge of the screen lights up twice.
PanelWindow {
    id: flash
    property bool on: false
    Connections { target: Notices; enabled: Settings.all.flashes ?? false; function onCame() { if (!flash.on) flash.screen = Desk.near(); flash.on = true; beat.restart(); } }
    visible: on
    color: "transparent"
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glos-flash"
    Rectangle { id: light; anchors.fill: parent; opacity: 0; color: "transparent"; border { width: 14; color: "#8fe4ff" } Rectangle { anchors { fill: parent; margins: 14 } color: Qt.rgba(1, 1, 1, 0.22) } }
    SequentialAnimation {
        id: beat
        loops: 2
        NumberAnimation { target: light; property: "opacity"; to: 1; duration: 140 }
        NumberAnimation { target: light; property: "opacity"; to: 0; duration: 420 }
        onFinished: flash.on = false
    }
}
