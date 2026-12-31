import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets

// The screens as they stand on the desk. A click picks one, and pulling one puts it on another side of the main screen.
Rectangle {
    id: map
    property var screens: [] // { name, title, w, h, side, shift, on }
    property string main
    property string picked
    signal chosen(string name)
    signal moved(string name, string side, real shift)

    readonly property var spots: { const m = screens.reduce((all, s) => { all[s.name] = s; return all; }, {}); return m[main] ? Screens.lie(main, m) : {} }
    readonly property rect whole: {
        const all = Object.values(spots);
        if (!all.length) return Qt.rect(0, 0, 1, 1);
        const l = Math.min(...all.map(r => r.x)), t = Math.min(...all.map(r => r.y));
        return Qt.rect(l, t, Math.max(...all.map(r => r.x + r.width)) - l, Math.max(...all.map(r => r.y + r.height)) - t);
    }
    // The main one stays large enough to see when others stand around it.
    readonly property real zoom: Math.min((width - 120) / whole.width, (height - 64) / whole.height, 0.11)

    width: parent?.width ?? 0
    height: 224
    radius: 13
    color: Tone.card
    clip: true

    Repeater {
        model: map.screens
        Item {
            id: one
            required property var modelData
            readonly property bool main: modelData.name === map.main
            readonly property rect spot: map.spots[modelData.name] ?? Qt.rect(0, 0, 100, 60)
            readonly property real homeX: (map.width - map.whole.width * map.zoom) / 2 + (spot.x - map.whole.x) * map.zoom
            readonly property real homeY: (map.height - map.whole.height * map.zoom) / 2 + (spot.y - map.whole.y) * map.zoom
            property point pull: Qt.point(0, 0)
            x: homeX + pull.x; y: homeY + pull.y; z: hand.pressed ? 2 : main ? 0 : 1
            width: spot.width * map.zoom; height: spot.height * map.zoom
            opacity: modelData.on ? 1 : 0.45
            Behavior on x { enabled: !hand.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !hand.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            RectangularShadow { anchors { fill: parent; margins: 3 } offset: Qt.vector2d(0, 4); radius: 9; blur: 12; color: Qt.rgba(0, 20 / 255, 45 / 255, 0.35) }
            ClippingRectangle {
                anchors { fill: parent; margins: 3 }
                radius: 9
                color: "black"
                Image { anchors.fill: parent; source: Settings.all.wallpaper ? Settings.file(Settings.all.wallpaper) : Look.night ? "night.jpg" : "day.jpg"; sourceSize.width: 320; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                // The taskbar, on the one that has it.
                Row {
                    visible: one.main
                    anchors { left: parent.left; bottom: parent.bottom; margins: 5 }
                    Rectangle { width: one.width * 0.38; height: 6; radius: 3; color: Qt.rgba(1, 1, 1, 0.72) }
                    Item { width: one.width * 0.40; height: 1 }
                    Rectangle { width: one.width * 0.12; height: 6; radius: 3; color: Qt.rgba(1, 1, 1, 0.72) }
                }
            }
            Rectangle {
                anchors { fill: parent; margins: 0.5 }
                radius: 11.5; color: "transparent"
                border { width: 2.5; color: map.picked === one.modelData.name ? "#2f9bee" : "transparent" }
            }
            Words { anchors { fill: parent; margins: 8 } align: Text.AlignHCenter; size: 12.5; weight: Font.DemiBold; text: one.modelData.title; elide: Text.ElideRight }

            MouseArea {
                id: hand
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: one.modelData.title
                Accessible.checked: map.picked === one.modelData.name
                readonly property bool loose: !one.main && one.modelData.on && map.screens.length > 1
                cursorShape: !loose ? Qt.ArrowCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point from
                onPressed: mouse => { from = mapToItem(map, mouse.x, mouse.y); map.chosen(one.modelData.name); }
                onPositionChanged: mouse => { if (!pressed || !loose) return; const p = mapToItem(map, mouse.x, mouse.y); one.pull = Qt.point(p.x - from.x, p.y - from.y); }
                onCanceled: one.pull = Qt.point(0, 0)
                onReleased: {
                    const far = Math.hypot(one.pull.x, one.pull.y);
                    if (far > 6) {
                        // On which side of the main one its middle is, and how far from the middle of that side.
                        const m = map.spots[map.main], x = one.spot.x + one.pull.x / map.zoom + one.spot.width / 2 - m.width / 2, y = one.spot.y + one.pull.y / map.zoom + one.spot.height / 2 - m.height / 2;
                        const across = Math.abs(x) / (m.width + one.spot.width) >= Math.abs(y) / (m.height + one.spot.height);
                        const side = across ? (x < 0 ? "left" : "right") : y < 0 ? "above" : "below";
                        const edge = (across ? m.height - one.spot.height : m.width - one.spot.width) / 2, off = across ? y : x;
                        // Close to the middle, or to where the edges meet, it lines up.
                        map.moved(one.modelData.name, side, [0, edge, -edge].find(n => Math.abs(n - off) < 90) ?? off);
                    }
                    one.pull = Qt.point(0, 0);
                }
            }
        }
    }
}
