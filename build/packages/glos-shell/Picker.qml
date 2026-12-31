import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// After a window took one side of the screen: the other windows, offered for the free side.
PanelWindow {
    id: picker

    readonly property var place: Desk.pick
    // Kept while it fades out.
    property var last: ({ x: 726, y: 12, width: 702, height: 705, spot: "right", not: "" })
    onPlaceChanged: if (place) last = place
    readonly property bool small: last.height < 500
    readonly property var windows: Windows.all.filter(w => Windows.address(w) !== last.not)
    readonly property real wide: small ? (windows.length > 1 ? 140 : 190) : windows.length > 4 ? 200 : windows.length > 1 ? 280 : 380
    function whole(n) { return Math.round(n / 3) * 3 }

    screen: last.on ?? Desk.home
    visible: place !== null && windows.length > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { left: true; top: true }
    margins.left: whole(last.x) - 39
    margins.top: whole(last.y) - 39
    implicitWidth: whole(last.x + last.width) - whole(last.x) + 78
    implicitHeight: whole(last.y + last.height) - whole(last.y) + 78
    mask: Region { item: panel }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "glos-pick"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    HyprlandFocusGrab { windows: [picker]; active: picker.visible; onCleared: Desk.pick = null }
    onVisibleChanged: if (visible) keys.forceActiveFocus()

    Item {
        id: panel
        x: 39; y: 39
        width: picker.implicitWidth - 78; height: picker.implicitHeight - 78

        Sheet { anchors.fill: parent; radius: 22; drop: Qt.vector3d(12, 26, 0.28) }
        Item { id: keys; focus: true; Keys.onEscapePressed: Desk.pick = null }

        Words {
            x: 50; y: cards.y - (picker.small ? 38 : 54)
            width: panel.width - 100; height: 30
            align: Text.AlignHCenter
            size: picker.small ? 16 : 18; weight: Font.DemiBold
            text: "Pick a window for this side"
        }
        Press {
            id: shut
            x: panel.width - 44; y: 10
            width: 34; height: 34
            name: "Leave this side empty"
            onUsed: Desk.pick = null
            Slab { anchors.fill: parent; visible: shut.lit; high: Qt.rgba(1, 1, 1, 0.24); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.22) }
            Glyph { anchors.centerIn: parent; size: 13; thick: 3; path: Icons.cross }
        }

        // Each row stands in the middle.
        Column {
            id: cards
            readonly property real gap: picker.small ? 18 : 28
            readonly property int across: Math.max(1, Math.min(picker.windows.length, Math.floor((panel.width - 40 + gap) / (picker.wide + gap))))
            readonly property var rows: { const all = picker.visible ? picker.windows : [], r = []; for (let i = 0; i < all.length; i += across) r.push(all.slice(i, i + across)); return r; }
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(picker.small ? 50 : 66, (panel.height - height) / 2 + (picker.small ? 14 : 20))
            spacing: gap
            Repeater {
              model: cards.rows
              Row {
                id: line
                required property var modelData
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: cards.gap
                Repeater {
                model: line.modelData
                Press {
                    id: card
                    required property var modelData
                    width: picker.wide; height: Math.round(picker.wide * 214 / 320) + 32
                    name: modelData?.title ?? ""
                    scale: lit ? 1.025 : 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    onUsed: { const to = picker.last.spot; Desk.pick = null; Desk.tell(`glos_snap("${Windows.address(modelData)}", "${to}")`) }

                    Item {
                        width: parent.width; height: parent.height - 32
                        RectangularShadow { anchors.fill: parent; radius: 14; blur: card.lit ? 26 : 14; spread: card.lit ? 2 : 0; offset.y: card.lit ? 0 : 5; color: card.lit ? Qt.rgba(90 / 255, 200 / 255, 1, 0.75) : Qt.rgba(0, 24 / 255, 70 / 255, 0.34) }
                        ClippingRectangle {
                            anchors.fill: parent
                            radius: 14
                            color: Look.dim ? "#1b2530" : "#cfe6f5"
                            ScreencopyView { anchors.centerIn: parent; captureSource: picker.visible ? card.modelData : null; live: true; constraintSize: Qt.size(parent.width, parent.height) }
                        }
                        Rectangle { anchors.fill: parent; radius: 14; color: "transparent"; border { width: card.lit ? 2 : 1; color: Qt.rgba(1, 1, 1, card.lit ? 1 : 0.55) } }
                    }
                    Row {
                        id: label
                        readonly property real room: card.width - 30
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                        height: 24; spacing: 7
                        AppPicture { y: 1; size: 22; app: card.modelData ? Apps.of(card.modelData.appId) : null }
                        Words { width: Math.min(implicitWidth, label.room); height: 24; size: 14; text: card.modelData?.title || (card.modelData ? Apps.of(card.modelData.appId).name : ""); elide: Text.ElideRight }
                    }
                }
                }
              }
            }
        }
    }
}
