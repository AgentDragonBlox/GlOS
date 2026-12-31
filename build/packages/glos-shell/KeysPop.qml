import GlOS
import QtQuick
import Quickshell
import Quickshell.Wayland

// Both keyboards in a drop of glass, when somebody changes from one to the other. The light flows to the one that types now.
PanelWindow {
    id: pop
    property bool on: false
    readonly property var both: [Boards.main, Boards.second]
    readonly property int at: Boards.now === Boards.second ? 1 : 0
    Connections { target: Boards; function onNowChanged() { if (Boards.second && !Desk.locked) { if (!pop.on) pop.screen = Desk.near(); pop.on = true; leave.restart(); } } }
    Timer { id: leave; interval: 1300; onTriggered: pop.on = false }

    visible: on
    color: "transparent"
    anchors { bottom: true }
    margins.bottom: 84 + Desk.rise
    implicitWidth: Math.ceil((row.width + 38) / 2) * 2; implicitHeight: 74
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glos-level"
    TipGlass { id: glass; x: 15; y: 15; width: pop.width - 30; height: 44; radius: 22 }
    Slab {
        readonly property Item to: names.count > pop.at ? names.itemAt(pop.at) : null
        x: row.x + (to?.x ?? 0); y: 19; width: to?.width ?? 0; height: 36; radius: 18
        high: Look.black ? "#7a828e" : "#46a1ec"; upper: Look.black ? "#4a515c" : "#1470c4"; lower: Look.black ? "#3b414b" : "#0a5fb0"; base: Look.black ? "#59616d" : "#1c80d2"
        glossy: true
        lit: Qt.vector3d(1, 0, 0.7)
        Behavior on x { enabled: pop.on; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on width { enabled: pop.on; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    }
    Row {
        id: row
        x: 19; y: 19
        Repeater {
            id: names
            model: pop.both
            Words { required property string modelData; width: Math.min(230, implicitWidth) + 32; height: 36; align: Text.AlignHCenter; size: 14; weight: Font.DemiBold; elide: Text.ElideRight; text: Boards.called(modelData) }
        }
    }
}
