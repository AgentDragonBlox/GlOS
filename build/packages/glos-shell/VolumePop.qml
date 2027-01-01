import GlOS
import QtQuick
import Quickshell
import Quickshell.Wayland

// The volume or the brightness, shown for a moment when it changes and nothing on screen shows it already.
Scope {
    id: pop
    property bool light: false // the brightness, not the volume
    property bool ready: false // the first value at the start is not a change

    Connections {
        target: Machine
        function onVolumeChanged() { pop.rise(false) }
        function onMutedChanged() { pop.rise(false) }
        function onDimmed() { pop.rise(true) }
        function onSpeakerChanged() { other.restart() }
    }
    Timer { interval: 3000; running: true; onTriggered: pop.ready = true }
    Timer { id: other; interval: 700 } // something else plays now: its volume is another one, but nobody changed it
    Timer { id: tap; interval: 150; onTriggered: if (!Machine.silent && (pop.light || !other.running)) Sounds.play("volume") } // once the key or the slider is let go
    function rise(lit: bool): void {
        if (!ready) return;
        light = lit;
        tap.restart();
        if (Desk.open === "control") return;
        if (!Desk.level) level.screen = Desk.near();
        Desk.level = true;
        leave.restart();
    }
    Timer { id: leave; interval: 1400; onTriggered: Desk.level = false }

    PanelWindow {
        id: level
        visible: Desk.level
        color: "transparent"
        anchors { right: true; bottom: true }
        margins { right: 24; bottom: 72 + Desk.rise }
        implicitWidth: 246; implicitHeight: 72
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "glos-level"
        TipGlass { id: glass; x: 15; y: 15; width: 216; height: 42; radius: 21 }
        Shaded {
            anchors.fill: glass
            Glyph { x: 15; y: 12; size: 18; path: pop.light ? Icons.sun : Icons.speaker + (Machine.silent ? Icons.mute : Icons.loud) }
        }
        Slab { x: 60; y: 32; width: 110; height: 8; radius: 5; high: Qt.rgba(0, 14 / 255, 32 / 255, 0.38); dent: Qt.vector3d(1, 3, 0.45); lip: 0.2 }
        Rectangle {
            x: 60; y: 32
            width: Math.max(8, 110 * Math.min(100, pop.light ? Machine.brightness : Machine.volume) / 100); height: 8
            radius: 4
            visible: pop.light || !Machine.silent
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#8fe4ff" } GradientStop { position: 1; color: "#2f9fee" } }
        }
        Words { x: 172; y: 15; width: 48; height: 42; align: Text.AlignRight; size: 13; weight: Font.DemiBold; text: pop.light ? Machine.brightness + "%" : Machine.muted ? "Off" : Machine.volume + "%" }
    }
}
