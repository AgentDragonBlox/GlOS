import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

// What rises from a button of the bar under the pointer: the app's name,
// or small live pictures of its windows. A click on a picture brings that window up.
Scope {
    id: tips

    // What is wanted, and what is shown: it comes after a short wait, and goes when the pointer has left.
    readonly property var wanted: Desk.open === "" && Desk.view === "" ? Desk.tip : null
    property var shown: null
    readonly property var windows: (shown?.windows ?? []).filter(w => Windows.all.includes(w)).slice(0, 5)
    readonly property bool peeking: windows.length > 0 && (Settings.all.peek ?? true)
    Binding { target: Desk; property: "tipInUse"; value: over.hovered }

    onWantedChanged: {
        if (wanted) { leave.stop(); wait.restart(); }
        else { wait.stop(); peeking ? leave.restart() : shown = null; }
    }
    Timer { id: wait; interval: 300; onTriggered: tips.shown = tips.wanted }
    Timer { id: leave; interval: 220; onTriggered: if (!over.hovered) tips.shown = null }
    Connections { target: Desk; function onOpenChanged() { tips.shown = null } function onViewChanged() { tips.shown = null } }

    PanelWindow {
        id: label
        readonly property real wide: Math.ceil((text.implicitWidth + 24) / 3) * 3
        visible: tips.shown !== null && !tips.peeking && Desk.open === ""
        color: "transparent"
        screen: Desk.here
        anchors { left: true; bottom: true }
        margins.left: Math.round(((tips.shown?.at ?? 0) - wide / 2 - 15) / 3) * 3
        margins.bottom: 72
        implicitWidth: wide + 30; implicitHeight: 57
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: Desk.layer
        WlrLayershell.namespace: "glos-tip"
        TipGlass {
            x: 15; y: 15
            width: label.wide; height: 27
            radius: 13.5
        }
        Words { id: text; x: 15; y: 15; width: label.wide; height: 27; align: Text.AlignHCenter; size: 12.5; text: tips.shown?.name ?? "" }
    }

    PanelWindow {
        id: peek
        readonly property real wide: 12 + 162 * Math.max(1, tips.windows.length) + 6 * Math.max(0, tips.windows.length - 1)
        visible: tips.peeking && Desk.open === ""
        color: "transparent"
        screen: Desk.here
        anchors { left: true; bottom: true }
        margins.left: Math.max(3, Math.round(((tips.shown?.at ?? 0) - wide / 2 - 15) / 3) * 3)
        margins.bottom: 72
        implicitWidth: wide + 30; implicitHeight: 171
        exclusionMode: ExclusionMode.Ignore
        mask: Region { item: box }
        WlrLayershell.layer: Desk.layer
        WlrLayershell.namespace: "glos-peek"

        TipGlass {
            id: box
            x: 15; y: 15
            width: peek.wide; height: 141
            radius: 17
            HoverHandler { id: over; onHoveredChanged: if (!hovered && !tips.wanted) leave.restart() }

            Row {
                x: 6; y: 6
                spacing: 6
                Repeater {
                    model: ScriptModel { values: tips.windows }
                    Item {
                        id: card
                        required property var modelData
                        width: 162; height: 129

                        AppPicture { x: 5; y: 3; size: 15; app: tips.shown?.app }
                        Words { x: 26; width: 134 - (shut.visible ? 20 : 0); height: 21; size: 12.5; text: card.modelData?.title ?? ""; elide: Text.ElideRight }

                        Item {
                            y: 23
                            width: 162; height: 106
                            RectangularShadow { anchors.fill: parent; radius: 11; blur: 7; offset.y: 2; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.3) }
                            ClippingRectangle {
                                anchors.fill: parent
                                radius: 11
                                color: Look.dim ? "#1b2530" : "#cfe6f5"
                                ScreencopyView {
                                    anchors.centerIn: parent
                                    captureSource: peek.visible ? card.modelData : null
                                    live: true
                                    constraintSize: Qt.size(162, 107)
                                }
                            }
                            Rectangle { anchors { fill: parent; margins: -0.5 } radius: 11.5; color: press.lit ? Qt.rgba(1, 1, 1, 0.14) : "transparent"; border { width: press.lit ? 1.5 : 0.75; color: Qt.rgba(1, 1, 1, press.lit ? 0.95 : 0.55) } }
                        }
                        Press {
                            id: press
                            anchors.fill: parent
                            name: card.modelData?.title ?? ""
                            onUsed: { tips.shown = null; Windows.show(card.modelData) }
                        }
                        Press {
                            id: shut
                            visible: press.containsMouse || containsMouse
                            x: 140; y: 0
                            width: 22; height: 20
                            name: "Close " + press.name
                            onUsed: card.modelData.close()
                            Rectangle { anchors.fill: parent; radius: 10; color: shut.containsMouse ? "#e4472f" : "transparent" }
                            Glyph { anchors.centerIn: parent; size: 11; thick: 3.6; path: Icons.cross }
                        }
                    }
                }
            }
        }
    }
}
