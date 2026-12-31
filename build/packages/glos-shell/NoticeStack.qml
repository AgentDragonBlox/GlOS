import GlOS
import QtQuick
import Quickshell
import Quickshell.Wayland

// Messages rise above the clock, newest at the bottom, and leave by themselves.
// While the Control Centre is open, the ones not dealt with wait above it.
Scope {
    id: stack

    // A surface's height, so the sheet ends on whole screen dots: 77 around it, and all of it a multiple of 3.
    function fit(tall: real): real { return Math.ceil((tall - 1) / 3) * 3 + 1 }

    Variants {
        id: popups
        model: Desk.there && Desk.open === "" ? Notices.showing : []
        PanelWindow {
            id: popup
            required property var modelData
            readonly property real tall: stack.fit(card.tall)
            readonly property real below: {
                let sum = 0;
                for (const p of popups.instances)
                    if (p !== popup && p.modelData.key > modelData.key) sum += p.tall + 8;
                return Math.round(sum / 3) * 3;
            }
            color: "transparent"
            screen: Notices.on
            anchors { right: true; bottom: true }
            margins.bottom: 51 + Desk.rise + below + (Desk.level ? 48 : 0)
            implicitWidth: 387; implicitHeight: tall + 77
            exclusionMode: ExclusionMode.Ignore
            mask: Region { item: sheet }
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "glos-notice"
            TipGlass { id: sheet; x: 39; y: 38; width: 324; height: popup.tall; radius: 22 } // clear, blue or dark, as chosen in Settings
            Notice { id: card; x: 39; y: 38; notice: popup.modelData; onClosed: Notices.drop(popup.modelData) }
            // Not while the pointer is on it: someone may still be reading.
            HoverHandler { id: over }
            Timer { interval: popup.modelData.stay; running: !popup.modelData.urgent && !over.hovered; onTriggered: Notices.hide(popup.modelData) }
        }
    }

    PanelWindow {
        id: waiting
        readonly property real room: stack.fit(Math.min(300, 52 + list.contentHeight + 14))
        visible: Desk.open === "control" && Notices.kept.length > 0
        color: "transparent"
        screen: Desk.here
        anchors { right: true; bottom: true }
        margins.bottom: 51 + Desk.rise + 360 // above the Control Centre
        implicitWidth: 387; implicitHeight: room + 77
        exclusionMode: ExclusionMode.Ignore
        mask: Region { item: board }
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "glos-notice"
        Component.onCompleted: Desk.bars.push(waiting)

        TipGlass { id: board; x: 39; y: 38; width: 324; height: waiting.room; radius: 22 }
        Item {
            x: 39; y: 38
            width: 324; height: waiting.room
            Words { x: 18; y: 8; height: 34; size: 14; weight: Font.DemiBold; text: Notices.kept.length === 1 ? "1 message" : Notices.kept.length + " messages" }
            Press {
                id: wipe
                x: 324 - 92; y: 11
                width: 80; height: 28
                name: "Clear all"
                onUsed: Notices.clear()
                Slab { anchors.fill: parent; high: Qt.rgba(1, 1, 1, wipe.lit ? 0.22 : 0.10); lit: Qt.vector3d(1, 0.7, 0.60); ring: Qt.vector2d(0.8, 0.22) }
                Words { anchors.fill: parent; align: Text.AlignHCenter; size: 12.5; text: wipe.name }
            }
            Pane {
                x: 8; y: 46
                width: 308; height: waiting.room - 54
                radius: 15
                ListView {
                    id: list
                    anchors { fill: parent; margins: 4 }
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel { values: waiting.visible ? Notices.kept : []; objectProp: "key" }
                    delegate: Notice { required property var modelData; width: 300; notice: modelData; onClosed: Notices.drop(modelData) }
                }
            }
        }
    }
}
