import GlOS
import QtQuick

// The mouse on the gadgets. It lies on the wallpaper, which stays still, so a gadget can follow the pointer exactly.
// Gadgets let the mouse through to here, apart from the buttons on them.
Item {
    id: hands
    anchors.fill: parent

    Timer { id: gone; interval: 160; onTriggered: Shelf.over = "" }
    Repeater {
        model: Shelf.kinds
        MouseArea {
            id: hand
            required property var modelData
            readonly property string kind: modelData.kind
            readonly property var now: Shelf.now(kind)
            readonly property real scaled: now ? now.glass.width / modelData.wide : 1
            readonly property int room: 8
            // The middle of a round corner lies this far in from the corner of the box.
            readonly property real dip: (kind === "clock" && now ? now.glass.width / 2 : modelData.round) * 0.293
            property var start: null
            property bool dragged: false

            visible: now !== null
            z: start ? 1 : 0
            x: (now?.glass.x ?? 0) - room; y: (now?.glass.y ?? 0) - room
            width: (now?.glass.width ?? 0) + room * 2; height: (now?.glass.height ?? 0) + room * 2
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            preventStealing: true
            cursorShape: !start && part === "" || part === "move" ? (dragged ? Qt.ClosedHandCursor : Qt.ArrowCursor) : part === "corner" ? (now?.left ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : Qt.ArrowCursor
            property string part: ""
            function partAt(x: real, y: real): string {
                const l = room + dip, r = width - room - dip, t = l, b = height - room - dip, near = (cx, cy) => Math.hypot(x - cx, y - cy) < 15;
                return near(r, t) ? "close" : near(now?.left ? r : l, b) ? "corner" : "move";
            }
            function look(mouse: var): void {
                gone.stop();
                Shelf.over = kind;
                Shelf.pointer = Qt.point((mouse.x - room) / scaled, (mouse.y - room) / scaled);
                if (!pressed) part = partAt(mouse.x, mouse.y);
                Shelf.part = part;
            }
            onEntered: { gone.stop(); Shelf.over = kind }
            onExited: if (!pressed) { part = ""; Shelf.part = ""; gone.restart() }
            property bool finger: false // asked at the press: Qt says of every long press that it was one
            onPressed: mouse => {
                finger = mouse.source === Qt.MouseEventSynthesizedByQt;
                part = partAt(mouse.x, mouse.y); // a finger was not here before it pressed
                look(mouse);
                if (mouse.button === Qt.RightButton) { const p = mapToItem(hands, mouse.x, mouse.y); Desk.askAt(p.x, p.y, kind, null); return; }
                start = { at: mapToItem(hands, mouse.x, mouse.y), was: now };
                dragged = false;
            }
            pressAndHoldInterval: 500
            onPressAndHold: mouse => { if (finger) { if (dragged || part === "corner") return; start = null; Shelf.moving = null; const p = mapToItem(hands, mouse.x, mouse.y); Desk.askAt(p.x, p.y, kind, null) }
                else mouse.accepted = false } // a finger has no right button
            onPositionChanged: mouse => {
                look(mouse);
                if (!start) return;
                const p = mapToItem(hands, mouse.x, mouse.y), dx = p.x - start.at.x, dy = p.y - start.at.y, g = start.was;
                if (!dragged && Math.hypot(dx, dy) < 6) return;
                if (part === "close") return;
                dragged = true;
                if (part === "move") { Shelf.moving = Shelf.lined(Shelf.laid(kind, g.right - dx, g.top + dy, g.size), Shelf.others(kind)); return; }
                // The side of the screen it hangs on stays where it is.
                const w = g.glass.width, h = g.glass.height, wide = w + (g.left ? dx : -dx), high = h + dy;
                Shelf.moving = Shelf.pulled(g, g.size * (wide * w + high * h) / (w * w + h * h));
            }
            onReleased: mouse => {
                if (!containsMouse) { Shelf.part = ""; gone.restart() } // it left while it was held, and says so only once
                if (!start) return;
                const was = dragged;
                start = null; dragged = false;
                if (was) { if (Shelf.moving) Shelf.put(Shelf.moving, part !== "move"); Shelf.moving = null; }
                else if (part === "close" && partAt(mouse.x, mouse.y) === "close") { Shelf.remove(kind); Shelf.over = ""; }
                else if (part === "move") Shelf.pressed(kind, Qt.point((mouse.x - room) / scaled, (mouse.y - room) / scaled));
            }
            onCanceled: { start = null; dragged = false; Shelf.moving = null; gone.restart() }
            onWheel: wheel => { const n = Roll.level(wheel); if (n) Shelf.rolled(kind, n > 0 ? 1 : -1) }
        }
    }
}
