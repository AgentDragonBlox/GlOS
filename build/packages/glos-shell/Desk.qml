pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland

// What is open on the desktop, and what the pieces ask of each other.
Singleton {
    id: desk

    // One menu at a time: "start", "control", "find", "jump", "folder" or "menu".
    property string open: ""
    property bool locked: false // the lock screen covers everything
    signal lock
    // While a password is asked for nothing opens behind it, or the password could end up being typed there.
    property bool asking: false
    onAskingChanged: if (asking) close()
    property string wanted: "" // the first letters for search, when typing starts elsewhere
    // Hyprland cannot give the keyboard from one menu to another without losing letters or waking the app behind.
    // So when typing starts in the start menu, that keeps the keyboard, out of sight, and search shows its line.
    property bool carrying: false
    property var line: ({ text: "", anchor: 0, at: 0 }) // what the start menu has
    property QtObject search // the window of search
    signal edited(var line) // changed in search with the mouse
    signal pressed(int key) // up, down or enter
    // The bars stay in use while a menu is open.
    property list<QtObject> bars

    // The right bar has one more button on a laptop that is folded back: the keyboard on the screen.
    readonly property int trayWide: 268 + (Fold.handy ? 33 : 0)
    property bool typing: false // that keyboard is open
    property bool typed: false // it was asked for with its button, so it stays when no text field is in use
    property bool writing: false // in a gadget
    property bool noTyping: false // it was put away by hand, so it stays away until the next text field
    property int keysTop: 0 // where it begins
    readonly property int rise: typing ? Math.max(0, Math.round(((Quickshell.screens[0]?.height ?? 810) - keysTop - 78) / 3) * 3) : 0 // what stands on the bars goes up with it

    // The name or preview over a button of the bar: { at, name, icon, windows } or null.
    property var tip: null
    // The volume is showing above the clock, so messages stay above it.
    property bool level: false

    // Where the desktop was clicked with the right button, and on what: { x, y, gadget, icon }.
    property var spot: null
    function askAt(x: real, y: real, gadget: string, icon: var): void { close(); spot = { x: x, y: y, gadget: gadget, icon: icon ?? null }; open = "menu" }

    // The app folder that is open: { id, edit, x, y }. Without a y it stands on the bar.
    property var folder: null
    function showFolder(id: string, edit: bool, x: var, y: var): void {
        const tile = x === undefined && edit ? Shelf.now("folder-" + id) : null; // a new one opens over its tile
        close();
        folder = { id: id, edit: edit, x: tile ? tile.glass.x + tile.glass.width / 2 : x ?? 195, y: tile ? tile.glass.y + tile.glass.height / 2 : y };
        open = "folder";
    }

    // The app whose jump list is open, and where its button is: { at, app, windows }.
    property var jump: null

    // ---- The bars step aside for a window that fills the screen, or always when that is chosen.
    property int covered: 0 // 1: a window fills the screen. 2: an app shows a film or a game over everything.
    property bool low: false // the pointer is down where the bars are
    property bool tipInUse: false
    property bool raised: true
    readonly property bool barsHide: typing || view === "" && (covered > 0 || (Settings.all.barHides ?? false))
    readonly property bool wantBars: !typing && (low || open !== "" || tipInUse)
    readonly property bool down: barsHide && !raised
    onWantBarsChanged: { if (wantBars) { settle.stop(); raised = true; } else settle.restart() }
    onBarsHideChanged: if (barsHide && !wantBars) raised = false
    Timer { id: settle; interval: 380; onTriggered: desk.raised = false }
    // Only this layer stays in front of an app in real full screen.
    readonly property int layer: covered === 2 ? WlrLayer.Overlay : WlrLayer.Top
    // Over an app the bars are smokier, so their white words stay readable.
    readonly property color barTint: covered === 0 && !hides ? Look.barTint
        : Look.black ? Qt.rgba(6 / 255, 8 / 255, 12 / 255, 0.40)
        : Look.blue ? (Look.night ? Qt.rgba(8 / 255, 34 / 255, 72 / 255, 0.44) : Qt.rgba(0, 70 / 255, 168 / 255, 0.44))
        : Qt.rgba(14 / 255, 18 / 255, 24 / 255, Look.night ? 0.30 : 0.34)

    // ---- The open windows view: "flat" side by side, "flip" for Flip 3D, or "" when it is closed.
    property string view: ""
    property var cards: [] // what the desktop laid out: { address, corners: four points, plane: how the picture stands in the room }
    property var laying: []
    function showWindows(way: string): void {
        if (asking) return;
        close();
        view = way;
        Settings.set("view", way);
        tell(`glos_view("${way}", {${Windows.inOrder.map(w => `"${Windows.address(w)}"`).join(",")}})`);
    }
    function leaveView(address: string): void { if (view !== "") tell(address ? `glos_view_end("${address}")` : "glos_view_end()") }

    // ---- The free side of the screen, offered to another window: { x, y, width, height, spot, not } or null.
    property var pick: null

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "custom" || !event.data.startsWith("glos ")) return;
            const [what, ...rest] = event.data.slice(5).split(" ");
            if (what === "covered") desk.covered = Number(rest[0]);
            else if (what === "edge") desk.low = rest[0] === "1";
            else if (what === "pick") desk.pick = rest[0] === "none" ? null : { spot: rest[0], x: Number(rest[1]), y: Number(rest[2]), width: Number(rest[3]), height: Number(rest[4]), not: rest[5] };
            else if (what === "view") {
                if (rest[0] === "clear") desk.laying = [];
                else if (rest[0] === "at") desk.laying.push({ address: rest[1], corners: [0, 1, 2, 3].map(i => Qt.point(Number(rest[2 + i * 2]), Number(rest[3 + i * 2]))), plane: rest.slice(10).map(Number) });
                else if (rest[0] === "ready") desk.cards = desk.laying;
                else if (rest[0] === "lost") desk.tell(`glos_view_drop("${rest[1]}")`);
                else if (rest[0] === "over") { desk.view = ""; desk.cards = []; }
            }
        }
    }
    // Choices the desktop itself has to know.
    readonly property bool lights: Settings.all.buttons === "lights"
    readonly property bool hides: Settings.all.barHides ?? false
    onLightsChanged: tell(`hl.plugin.glos.look({ lights = ${lights} })`)
    onHidesChanged: tell(`glos_hides(${hides})`)
    readonly property bool smooth: Settings.all.glassEase ?? true
    readonly property bool light: (Settings.all.glassLight ?? true) && Machine.hasBattery && Machine.battery.state === UPowerDeviceState.Discharging
    onSmoothChanged: tell(`glos_ease(${smooth}, ${light})`)
    onLightChanged: tell(`glos_ease(${smooth}, ${light})`)
    Component.onCompleted: tell(`glos_hides(${hides}); glos_ease(${smooth}, ${light}); glos_hello()`)

    // A finger on the button of an open menu closes that menu before the button hears of it. Then it should not open again.
    property var dropped: ({ name: "", at: 0 })
    function drop(): void { dropped = { name: open, at: Date.now() }; close() }
    function toggle(name: string): void { if (open === "" && dropped.name === name && Date.now() - dropped.at < 300) return; open = open === name ? "" : name }
    function close(): void { open = ""; pick = null }
    function find(text: string): void { wanted = text; open = "find" }
    onOpenChanged: { if (asking && open !== "") { open = ""; return; } tip = null; if (open !== "") { pick = null; leaveView("") } if (open !== "find") { wanted = ""; carrying = false; } }

    function power(what: string): void {
        close();
        if (what === "lock") { lock(); return; }
        const does = { off: ["systemctl", "poweroff"], restart: ["systemctl", "reboot"], sleep: ["systemctl", "suspend"], out: ["hyprctl", "dispatch", "hl.dsp.exit()"] };
        Quickshell.execDetached(does[what]);
    }

    // Hyprland's own words, for what Quickshell has no button for.
    function tell(lua: string): void { Quickshell.execDetached(["hyprctl", "eval", lua]) }

    GlobalShortcut { appid: "glos"; name: "start"; description: "Open the start menu"; onReleased: desk.toggle("start") } // the key alone, so on letting go
    GlobalShortcut { appid: "glos"; name: "find"; description: "Search"; onPressed: desk.toggle("find") }
    GlobalShortcut { appid: "glos"; name: "control"; description: "Open the Control Centre"; onPressed: desk.toggle("control") }
    GlobalShortcut { appid: "glos"; name: "lock"; description: "Lock the screen"; onPressed: desk.lock() }
    GlobalShortcut { appid: "glos"; name: "desktop"; description: "Show the desktop"; onPressed: Windows.showDesktop() }
    GlobalShortcut { appid: "glos"; name: "windows"; description: "Show the open windows"; onPressed: desk.view ? desk.leaveView("") : desk.showWindows(Settings.all.view ?? "flat") }

    // The same for scripts: qs -p /usr/share/glos/shell ipc call desk toggle start
    IpcHandler {
        target: "desk"
        function toggle(name: string): void { desk.toggle(name) }
        function find(text: string): void { desk.find(text) }
        function windows(way: string): void { desk.showWindows(way) }
        function close(): void { desk.close() }
        function lock(): void { desk.lock() }
        // Brings the window of an app to the front, wherever it is.
        function front(id: string): void { const w = Windows.all.find(w => w.appId === id); if (w) Windows.show(w); }
    }

    // ---- The look. The bend and blur are Hyprland's work, so it hears of every change, at most 25 times a second.
    Connections {
        target: Look
        function onChanged() { if (!pace.running) pace.start(); }
    }
    readonly property bool bends: Settings.all.bend ?? true
    onBendsChanged: if (!pace.running) pace.start()
    Timer { id: pace; interval: 40; onTriggered: hypr.send() }
    Process {
        id: hypr
        property bool again: false
        function send(): void {
            if (running) { again = true; return; }
            command = ["hyprctl", "eval", `glos_glass("${Look.glass}", "${Look.night ? "night" : "day"}", ${Look.strength}, ${desk.bends})`];
            running = true;
        }
        onExited: if (again) { again = false; send(); }
    }
}
