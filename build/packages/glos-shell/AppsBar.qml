import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// The left bar: the start logo and the apps.
// The window is a little larger than the bar, so the soft shadow fits, and ends on whole screen dots at 4/3 scale.
PanelWindow {
    id: panel

    // The surface stays a multiple of 3 wide.
    readonly property var apps: Windows.apps
    readonly property int own: apps.filter(a => Apps.bar.includes(a)).length // pinned, and first in the row
    readonly property rect bar: Qt.rect(24, 22, Windows.barWide, 60)
    // Minimised windows pour into their button, so the desktop knows where each one is.
    readonly property string places: Windows.all.map(w => `[${JSON.stringify(w.appId)}]=${bar.x + middle(apps.findIndex(a => !a.folder && a.name === Apps.of(w.appId).name))}`).join(",")
    onPlacesChanged: Desk.tell(`glos_icons({${places}})`)
    function middle(index: int): real { return 93 + 53 * index }

    // Dragging a pinned app along the bar: which one, how far, and the place it would get. The others make room.
    // A button that goes away takes the end of the press with it, so then nothing is held any more.
    property int held: -1
    onAppsChanged: held = -1
    property int goal: -1
    property real dragged: 0
    function place(index: int): int { return held < 0 || index === held ? index : index > held && index <= goal ? index - 1 : index < held && index >= goal ? index + 1 : index }
    function drop(): void {
        const from = apps[held], to = apps[goal];
        held = -1;
        if (from && to && from !== to) Apps.moveBar(from, to);
    }

    screen: Desk.here
    visible: Desk.there
    anchors { left: true; bottom: true }
    implicitWidth: bar.width + 51
    implicitHeight: 102
    exclusionMode: ExclusionMode.Ignore
    margins.bottom: Desk.down ? -implicitHeight : 0 // Hyprland makes the slide of it
    WlrLayershell.layer: Desk.layer
    WlrLayershell.namespace: "glos-bar-apps"
    color: "transparent"
    Component.onCompleted: Desk.bars.push(panel)
    // The strip below it counts as well: whoever throws the pointer to the bottom of the screen has hit the bar.
    mask: Region { x: panel.bar.x; y: panel.bar.y; width: panel.bar.width; height: panel.bar.height; radius: 30; Region { x: panel.bar.x + 12; y: panel.bar.y + 30; width: panel.bar.width - 24; height: 50 } }
    // The buttons stay the same ones when a window opens or closes. New ones under the pointer would swallow a click.
    ScriptModel { id: row; values: panel.apps; objectProp: "key" }
    property int turn: 0 // a button came or went

    BarGlass {
        anchors.fill: parent
        box: Qt.vector4d(panel.bar.x, panel.bar.y, panel.bar.width, panel.bar.height)
        radius: 30
        tint: Qt.vector4d(Desk.barTint.r, Desk.barTint.g, Desk.barTint.b, Desk.barTint.a)
    }

    Item {
        id: inner
        x: panel.bar.x; y: panel.bar.y
        width: panel.bar.width; height: panel.bar.height

        // One light per icon, so moving along the bar fades one out while the next comes up.
        Light {
            anchors.fill: parent
            lit: start.containsMouse || Desk.open === "start"
            at: 30
            pointer: Qt.vector2d(start.x + start.mouseX, start.y + start.mouseY)
        }
        Repeater {
            model: row
            Light {
                required property var modelData
                required property int index
                readonly property var button: { panel.turn; return buttons.itemAt(index); }
                anchors.fill: parent
                lit: (button?.area.containsMouse ?? false) || (Desk.open === "jump" && Desk.jump?.app.key === modelData.key) || (Desk.open === "folder" && Desk.folder?.id === modelData.folder)
                at: button ? button.x + 25 : panel.middle(index)
                hue: modelData.hue
                pointer: button ? Qt.vector2d(button.x + button.area.x + button.area.mouseX, button.y + button.area.y + button.area.mouseY) : Qt.vector2d(at, 30)
            }
        }

        Image {
            x: 0; y: 0
            width: 60; height: 60
            source: Look.night ? "icons/start-night.png" : "icons/start-day.png"
            sourceSize: Qt.size(60 * panel.devicePixelRatio, 60 * panel.devicePixelRatio)
            scale: start.pressed ? 0.95 : 1
            Behavior on scale { NumberAnimation { duration: 120 } }
        }
        // A right click beside the apps is for the bar itself.
        MouseArea { width: parent.width; height: 80; acceptedButtons: Qt.RightButton; onClicked: mouse => Desk.ask("bar", Desk.wide - panel.bar.x - mouse.x, null) }
        MouseArea {
            id: start
            x: 0; y: 0
            width: 64; height: 80
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            Accessible.role: Accessible.Button
            Accessible.name: "Start"
            onClicked: mouse => { if (mouse.button === Qt.RightButton) Desk.ask("bar", Desk.wide - panel.bar.x - 30, null); else Desk.toggle("start") }
        }

        Repeater {
            id: buttons
            model: row
            onItemAdded: panel.turn++
            onItemRemoved: panel.turn++
            Item {
                id: button
                required property var modelData
                required property int index
                readonly property alias area: area
                readonly property var windows: modelData.folder ? [] : Windows.all.filter(w => Apps.of(w.appId).name === modelData.name)
                readonly property bool front: windows.some(w => w.activated && !Windows.isAway(w))

                x: panel.held === index ? Math.max(68, Math.min(panel.middle(panel.own - 1) - 25, panel.middle(index) - 25 + panel.dragged)) : panel.middle(panel.place(index)) - 25
                y: 7; z: panel.held === index ? 1 : 0
                Behavior on x { enabled: panel.held >= 0 && panel.held !== button.index; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                width: 50; height: 46

                // Some apps take their time. Until the window is there, the line comes and goes.
                property bool starting: false
                onWindowsChanged: starting = false
                Timer { interval: 12000; running: button.starting; onTriggered: button.starting = false }

                // The small line under an open app: longer under the one in front.
                Item {
                    id: line
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: -1 }
                    readonly property bool here: button.windows.length > 0 || button.starting
                    width: !here ? 0 : button.front || button.starting ? 18 : 6
                    height: 3
                    opacity: !here ? 0 : button.starting ? beat.much : button.front ? 1 : 0.8
                    SequentialAnimation {
                        id: beat
                        property real much: 1
                        running: button.starting
                        loops: Animation.Infinite
                        NumberAnimation { target: beat; property: "much"; from: 1; to: 0.25; duration: 550; easing.type: Easing.InOutSine }
                        NumberAnimation { target: beat; property: "much"; from: 0.25; to: 1; duration: 550; easing.type: Easing.InOutSine }
                    }
                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    Behavior on opacity { enabled: !button.starting; NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    RectangularShadow {
                        anchors.fill: parent
                        radius: 2; blur: Look.night ? 7 : 6
                        color: Look.night ? Qt.rgba(130 / 255, 215 / 255, 1, 0.9) : Qt.rgba(1, 1, 1, 0.9)
                    }
                    Rectangle { anchors.fill: parent; radius: 1.5; color: "white" }
                }

                AppPicture {
                    anchors.centerIn: parent
                    app: button.modelData
                    scale: area.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                }

                // Reaches halfway to its neighbours and the full height of the bar, so the light never drops out in between.
                MouseArea {
                    id: area
                    x: -1.5; y: -7
                    width: 53; height: 80
                    hoverEnabled: true
                    Accessible.role: Accessible.Button
                    Accessible.name: button.modelData.name + (button.windows.length ? ", open" : "")
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    function tell(): void { if (Desk.moves(mapToItem(inner, mouseX, 0).x)) Desk.tip = { at: panel.bar.x + panel.middle(button.index), name: button.modelData.name, app: button.modelData, windows: button.windows } }
                    onContainsMouseChanged: {
                        if (containsMouse) tell();
                        else if (Desk.tip?.app === button.modelData)
                            Desk.tip = null;
                    }
                    function ask(): void { Desk.tip = null; Desk.jump = { at: panel.bar.x + panel.middle(button.index), app: button.modelData, windows: button.windows }; Desk.toggle("jump") }
                    property real from: 0
                    // Asked at the press: Qt says of every long press that it was a finger.
                    property bool finger: false
                    onPressed: mouse => { finger = mouse.source === Qt.MouseEventSynthesizedByQt; from = mapToItem(inner, mouse.x, 0).x }
                    onPositionChanged: mouse => {
                        if (Desk.still) tell();
                        if (!(pressedButtons & Qt.LeftButton) || button.index >= panel.own) return;
                        const way = mapToItem(inner, mouse.x, 0).x - from;
                        if (panel.held < 0 && Math.abs(way) < 16) return;
                        Desk.tip = null;
                        panel.dragged = way;
                        panel.goal = Math.max(0, Math.min(panel.own - 1, button.index + Math.round(way / 53)));
                        panel.held = button.index;
                    }
                    onReleased: if (panel.held >= 0) Qt.callLater(panel.drop) // after the click that comes with it
                    onCanceled: panel.held = -1
                    pressAndHoldInterval: 500
                    onPressAndHold: mouse => { if (panel.held >= 0) return; if (finger) ask(); else mouse.accepted = false } // a finger has no right button
                    // Opens it, brings it up, or puts it away when it is already in front. With more windows it goes round them.
                    // A hand is never quite still: moved a little and let go in its own place is a click too.
                    onClicked: mouse => {
                        if (panel.held >= 0 && panel.goal !== panel.held) return;
                        const open = button.windows, at = open.findIndex(w => w.activated && !Windows.isAway(w));
                        Desk.tip = null;
                        if (mouse.button === Qt.RightButton)
                            ask();
                        else if (button.modelData.folder) {
                            const id = button.modelData.folder;
                            if (Desk.open === "folder" && Desk.folder.id === id) Desk.close();
                            else if (Desk.dropped.name !== "folder" || Desk.folder?.id !== id || Date.now() - Desk.dropped.at > 300) Desk.showFolder(id, false, panel.bar.x + panel.middle(button.index));
                        } else if (!open.length || mouse.button === Qt.MiddleButton) {
                            if (button.starting && mouse.button !== Qt.MiddleButton) return; // it is on its way
                            button.starting = true;
                            Apps.open(button.modelData);
                        }
                        else if (at >= 0 && open.length === 1 && !Desk.view)
                            Windows.away(open[0]);
                        else
                            Windows.show(open[(at + 1) % open.length]);
                    }
                }
            }
        }
    }
}
