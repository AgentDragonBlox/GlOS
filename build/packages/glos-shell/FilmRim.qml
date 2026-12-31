import GlOS
import QtQuick
import Quickshell
import Quickshell.Wayland

// While a piece of the screen is recorded, a red rim lies around it: outside, so it is not in the film.
PanelWindow {
    id: rim
    readonly property var spot: Film.spot
    screen: spot?.screen ?? Desk.home
    visible: Film.on && spot !== null && !spot.whole
    color: "transparent"
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glos-shot"
    Rectangle { x: (rim.spot?.x ?? 0) - 5; y: (rim.spot?.y ?? 0) - 5; width: (rim.spot?.width ?? 0) + 10; height: (rim.spot?.height ?? 0) + 10; radius: rim.spot?.round ? rim.spot.round + 5 : 0; color: "transparent"; border { width: 3; color: "#ff5a4d" } }
}
