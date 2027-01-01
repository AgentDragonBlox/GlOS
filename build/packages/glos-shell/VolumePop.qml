import GlOS
import QtQuick
import Quickshell
import Quickshell.Wayland

// The volume, the brightness or the light under the keys, shown for a moment when it changes and nothing on screen shows it already.
// While the power button is held, it fills up to what comes next.
Scope {
    id: pop
    property string what: "sound" // or "screen" or "keys"
    readonly property bool light: what !== "sound"
    property bool ready: false // the first value at the start is not a change

    Connections {
        target: Machine
        function onVolumeChanged() { pop.rise("sound") }
        function onMutedChanged() { pop.rise("sound") }
        function onDimmed() { pop.rise("screen") }
        function onSpeakerChanged() { other.restart() }
    }
    Connections { target: KeyLight; function onChanged() { pop.rise("keys") } }
    Timer { interval: 3000; running: true; onTriggered: pop.ready = true }
    Timer { id: other; interval: 700 } // something else plays now: its volume is another one, but nobody changed it
    Timer { id: tap; interval: 150; onTriggered: if (!Machine.silent && (pop.light || !other.running)) Sounds.play("volume") } // once the key or the slider is let go
    function rise(of: string): void {
        if (!ready) return;
        what = of;
        power = false;
        tap.restart();
        if (Desk.open === "control") return;
        if (!Desk.level) level.screen = Desk.near();
        Desk.level = true;
        leave.restart();
    }
    Timer { id: leave; interval: 1400; onTriggered: if (!Desk.holding) Desk.level = false }
    property bool power: false
    property real filled: 0
    Timer { interval: 300; running: Desk.holding; onTriggered: { pop.power = true; fill.restart(); if (!Desk.level) level.screen = Desk.near(); Desk.level = true; } }
    NumberAnimation { id: fill; target: pop; property: "filled"; from: 0; to: 100; duration: 700 }
    Connections { target: Desk; function onHoldingChanged() { if (!Desk.holding && pop.power) { fill.stop(); leave.restart(); } } }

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
            Glyph { visible: pop.power || pop.light; x: 15; y: 12; size: 18; path: pop.power ? "M12 3v8M7.200 6.200a7.800 7.800 0 1 0 9.600 0" : pop.what === "keys" ? Icons.keys : Icons.sun }
            StatusMark { visible: !pop.power && !pop.light; x: 14; y: 11; kind: "sound"; off: Machine.silent; level: Machine.volume }
        }
        Slab { x: 60; y: 32; width: 110; height: 8; radius: 5; high: Qt.rgba(0, 14 / 255, 32 / 255, 0.38); dent: Qt.vector3d(1, 3, 0.45); lip: 0.2 }
        Rectangle {
            x: 60; y: 32
            width: Math.max(8, 110 * Math.min(100, pop.power ? pop.filled : pop.what === "keys" ? KeyLight.share : pop.light ? Machine.brightness : Machine.volume) / 100); height: 8
            radius: 4
            visible: pop.power || pop.light || !Machine.silent
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#8fe4ff" } GradientStop { position: 1; color: "#2f9fee" } }
        }
        Words { x: 172; y: 15; width: 48; height: 42; align: Text.AlignRight; size: 13; weight: Font.DemiBold; text: pop.power ? ({ off: "Off", sleep: "Sleep", dark: "Dark" })[Desk.button.hold] ?? "" : pop.what === "keys" ? KeyLight.now : pop.light ? Machine.brightness + "%" : Machine.muted ? "Off" : Machine.volume + "%" }
    }
}
