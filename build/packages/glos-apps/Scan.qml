import GlOS
import QtQuick
import QtQuick.Effects

// Scan: the scanner's glass on the left, where the page comes in under the light. Pages gather until they are saved.
AppWindow {
    id: win

    title: "Scan"
    width: 780; height: 560
    minimumWidth: 620; minimumHeight: 440
    visible: true
    paneLeft: width - 320
    paneBottom: 10

    property bool colour: true
    property bool fine: false
    property bool feeder: false
    property string kind: "pdf"
    readonly property bool some: scanner.pages.length > 0
    readonly property bool ready: scanner.name !== "" && (scanner.can.answers ?? false) && !scanner.busy && !scanner.saving
    property bool sure: false

    Scanner {
        id: scanner
        Component.onCompleted: look()
        onCanChanged: win.feeder = (can.feeder ?? false) && !(can.glass ?? true)
        onGrew: if (part > 0 && part < 0.98) bed.watched = true
        onPagesChanged: {
            // Many scanners give the whole page at once, when they are done. Then the light brings it in.
            if (pages.length > bed.had) { if (busy) bed.at = pages.length - 1; if (!bed.watched) sweep.restart(); bed.watched = false; }
            bed.had = pages.length;
            bed.at = Math.max(0, Math.min(bed.at, pages.length - 1));
        }
        onSaved: files => { if (files.length) { win.sure = true; Computer.start(["glos-files", "--show", files[0]]); win.close(); } }
    }
    // One that is switched on later appears by itself.
    Timer { running: scanner.all.length === 0 && !scanner.looking && win.active; interval: 3000; onTriggered: scanner.look() }
    onClosing: close => {
        if (sure || !some) return;
        close.accepted = false;
        ask.show(scanner.pages.length === 1 ? "The page is not saved" : scanner.pages.length + " pages are not saved", "", [{ name: "Do not save", go: () => { win.sure = true; win.close(); } }, { name: "Save", blue: true, go: () => scanner.save(win.kind) }]);
    }
    function go(): void { if (!ready) return; bed.at = scanner.pages.length; scanner.scan(colour, fine ? 400 : 200, feeder); }

    Shortcut { sequences: ["Ctrl+W"]; onActivated: win.close() }
    Shortcut { sequences: ["Ctrl+S"]; onActivated: scanner.save(win.kind) }
    Shortcut { sequences: ["Escape"]; enabled: scanner.busy; onActivated: scanner.stop() }
    Shortcut { sequences: ["Left", "PgUp"]; onActivated: bed.go(-1) }
    Shortcut { sequences: ["Right", "PgDown"]; onActivated: bed.go(1) }
    Shortcut { sequences: ["Delete"]; enabled: bed.now !== null && !scanner.busy; onActivated: scanner.drop(bed.at) }

    frame: [
        Item {
            id: bed
            property int at: 0
            property int had: 0
            property bool watched: false
            property real shown: 1
            NumberAnimation { id: sweep; target: bed; property: "shown"; from: 0; to: 1; duration: 900; easing.type: Easing.InOutSine }
            readonly property var now: scanner.busy && !sweep.running ? null : scanner.pages[at] ?? null
            readonly property real ratio: scanner.busy && scanner.part > 0 ? scanner.ratio : now?.ratio ?? 0.707
            function go(by: int): void { if (!scanner.busy) at = Math.max(0, Math.min(scanner.pages.length - 1, at + by)); }
            x: 0; y: 16
            width: win.pane.x; height: win.height - y
            WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: event => bed.go(Roll.pages(event)) }
            RectangularShadow { visible: bed.now !== null && !sweep.running; anchors.fill: plate; offset.y: 5; radius: 3; blur: 18; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.34) }
            Rectangle {
                id: plate
                readonly property real most: bed.height - 66
                height: Math.min(most, (bed.width - 52) / bed.ratio); width: height * bed.ratio
                x: (bed.width - width) / 2; y: (most - height) / 2 + 8
                radius: bed.now && !sweep.running ? 2 : 10
                color: bed.now && !sweep.running ? "white" : Qt.rgba(1, 1, 1, Look.dim ? 0.07 : 0.22)
                border { width: bed.now && !sweep.running ? 0 : 1; color: Qt.rgba(1, 1, 1, Look.dim ? 0.25 : 0.75) }
                Item { // a page that is there
                    visible: bed.now !== null
                    width: parent.width; height: parent.height * bed.shown
                    clip: sweep.running
                    Image {
                        readonly property int turn: bed.now?.turn ?? 0
                        x: (plate.width - width) / 2; y: (plate.height - height) / 2
                        rotation: turn
                        width: turn % 180 ? plate.height : plate.width; height: turn % 180 ? plate.width : plate.height
                        asynchronous: true; mipmap: true
                        sourceSize.height: 1300
                        source: bed.now ? "file://" + bed.now.file : ""
                    }
                }
                Item { // the page that comes in, as far as the light has been
                    visible: scanner.busy && !sweep.running
                    width: parent.width; height: parent.height * scanner.part
                    Behavior on height { enabled: scanner.part > 0; NumberAnimation { duration: 130 } }
                    clip: true
                    Image { width: plate.width; height: plate.height; cache: false; source: scanner.busy && scanner.part > 0 ? "image://scan/" + scanner.grown : "" }
                    id: come
                }
                Item { // the light
                    id: light
                    visible: scanner.busy || sweep.running
                    property real wait: 0
                    readonly property bool early: scanner.part === 0 // nothing to show yet: the light goes over the glass
                    SequentialAnimation on wait { running: light.visible && light.early; loops: Animation.Infinite; NumberAnimation { to: 1; duration: 2400; easing.type: Easing.InOutSine } NumberAnimation { to: 0; duration: 2400; easing.type: Easing.InOutSine } }
                    x: -8; width: parent.width + 16; height: 4
                    y: (sweep.running ? plate.height * bed.shown : early ? wait * plate.height : come.height) - 2
                    RectangularShadow { anchors.fill: parent; radius: 2; blur: 34; spread: 7; color: Qt.rgba(0.62, 0.93, 1, 0.9) }
                    Rectangle { anchors.fill: parent; radius: 2; color: "white" }
                }
            }
            Row {
                visible: win.some && !scanner.busy
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
                spacing: 8
                GlassKey { visible: scanner.pages.length > 1; name: "Page before"; path: Icons.back; enabled: bed.at > 0; onUsed: bed.go(-1) }
                GlassText { visible: scanner.pages.length > 1; anchors.verticalCenter: parent.verticalCenter; text: (bed.at + 1) + " of " + scanner.pages.length }
                GlassKey { visible: scanner.pages.length > 1; name: "Next page"; path: Icons.back; rotation: 180; enabled: bed.at < scanner.pages.length - 1; onUsed: bed.go(1) }
                GlassKey { name: "Turn it"; path: "M19 12a7 7 0 1 1-2.200-5.100M17.500 3v4.200h-4.200"; onUsed: scanner.turn(bed.at) }
                GlassKey { name: "Remove it"; path: Icons.bin; onUsed: scanner.drop(bed.at) }
            }
        }
    ]

    Column {
        id: rows
        x: 16; y: 14
        width: parent.width - 32
        spacing: 6
        DeviceCard {
            readonly property bool none: scanner.all.length === 0
            width: parent.width
            picture: "icon-scan"
            says: scanner.all.find(s => s.name === scanner.name)?.says ?? (none && scanner.looking ? "Looking…" : "No scanner found")
            how: none ? (scanner.looking ? "" : "Switch it on") : scanner.trouble || (scanner.busy ? "Scanning" : scanner.can.asked ? "Ready" : "")
            bad: !none && scanner.trouble !== ""
            enabled: scanner.all.length > 1 && !scanner.busy
            onUsed: menu.show(scanner.all.map(s => ({ name: s.says, tick: s.name === scanner.name, go: () => scanner.name = s.name })), win.pane.x + 16, win.pane.y + 74)
        }
        Item { width: 1; height: 4 }
        Wish {
            visible: scanner.can.colour ?? true
            name: "Colour"
            Choice { name: "Colour"; options: [{ value: true, name: "Colour" }, { value: false, name: "Grey" }]; value: win.colour; onPicked: v => win.colour = v }
        }
        Wish {
            name: "Detail"
            Choice { name: "Detail"; options: [{ value: false, name: "Normal" }, { value: true, name: "Fine" }]; value: win.fine; onPicked: v => win.fine = v }
        }
        Wish {
            visible: (scanner.can.feeder ?? false) && (scanner.can.glass ?? false)
            name: "Paper is"
            Choice { name: "Paper is"; options: [{ value: false, name: "On the glass" }, { value: true, name: "In the feeder" }]; value: win.feeder; onPicked: v => win.feeder = v }
        }
        Wish {
            name: "Save as"
            Choice { name: "Save as"; options: [{ value: "pdf", name: "Document" }, { value: "jpg", name: "Picture" }]; value: win.kind; onPicked: v => win.kind = v }
        }
    }
    Column {
        x: 16; width: parent.width - 32
        anchors { bottom: parent.bottom; bottomMargin: 16 }
        spacing: 8
        PageButton { width: parent.width; height: 36; blue: !win.some && !scanner.busy; name: scanner.busy ? "Stop" : win.some ? "Scan another page" : "Scan"; enabled: win.ready || scanner.busy; onUsed: scanner.busy ? scanner.stop() : win.go() }
        PageButton { visible: win.some; width: parent.width; height: 36; blue: true; name: "Save"; enabled: !scanner.busy && !scanner.saving; onUsed: scanner.save(win.kind) }
    }

    Acts { id: menu; parent: win.contentItem }
    Ask { id: ask; parent: win.contentItem; onAsked: Own.toFront() }
}
