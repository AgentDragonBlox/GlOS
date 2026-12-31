import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Beads of glass for the desktops of a screen, when somebody goes from one to another. The light flows to the one they are on.
PanelWindow {
    id: pop
    property bool on: false
    readonly property var monitor: Hyprland.focusedMonitor
    readonly property int now: monitor?.activeWorkspace?.id ?? 0
    readonly property var all: Spaces.on(monitor)
    readonly property int at: Math.max(0, all.findIndex(w => w.id === now))
    property string before: "" // the screen, so that only a change on the same one counts
    onNowChanged: {
        const same = before === (monitor?.name ?? "");
        before = monitor?.name ?? "";
        if (!same || now <= 0 || Desk.locked || Desk.view) return;
        if (!on) screen = Quickshell.screens.find(s => s.name === before) ?? Desk.home;
        on = true; leave.restart();
    }
    Timer { id: leave; interval: 1100; onTriggered: pop.on = false }

    visible: on && all.length > 0
    color: "transparent"
    anchors { bottom: true }
    margins.bottom: 84 + Desk.rise
    implicitWidth: Math.ceil((row.width + 58) / 2) * 2; implicitHeight: 66
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glos-level"
    TipGlass { x: 15; y: 15; width: pop.width - 30; height: 36; radius: 18 }
    Row {
        id: row
        x: 29; y: 28
        spacing: 9
        Repeater {
            model: pop.all.length
            Rectangle { width: 10; height: 10; radius: 5; color: Qt.rgba(1, 1, 1, 0.30); border { width: 1; color: Qt.rgba(1, 1, 1, 0.45) } }
        }
    }
    Slab {
        x: row.x + pop.at * 19 - 6; y: 27; width: 22; height: 12; radius: 6
        high: Look.black ? "#c8ced8" : "#8fd4ff"; base: Look.black ? "#9aa2ae" : "#3b9df0"; lit: Qt.vector3d(1, 0, 0.8)
        Behavior on x { enabled: pop.on; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
}
