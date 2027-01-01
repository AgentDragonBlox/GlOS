pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland

// What is open on the desktop, and what the pieces ask of each other.
Singleton {
    id: desk

    // ---- The screens. One is home: it has the taskbar, the icons and the gadgets.
    // The taskbar visits another one when the pointer rests at the bottom there, or a menu is opened there with the keyboard.
    readonly property var screens: Screens.all
    readonly property var home: Screens.home
    property string visited: ""
    readonly property var here: screens.find(s => s.name === visited) ?? home
    // A screen that goes away takes for good what stood on it. So what always stands somewhere is put away for a moment and set up again.
    property bool there: true
    property var had: []
    onScreensChanged: {
        const now = screens.map(s => s.name), lost = had.some(name => !now.includes(name));
        had = now;
        if (!lost) return;
        there = false;
        standing.restart();
        if (!now.includes(visited)) visited = "";
        close(); guide = shooting = false; leaveView("");
    }
    Timer { id: standing; interval: 200; onTriggered: { desk.there = true; if (!desk.barsHide || desk.wantBars) desk.raised = true; } }
    readonly property int wide: here?.width ?? 1440
    readonly property int high: here?.height ?? 810
    readonly property string homeName: home?.name ?? ""
    onHomeNameChanged: tell(`glos_home("${homeName}")`)
    function near(): var { return screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? home } // the one in use
    function visit(screen: var): void {
        homeward.stop();
        if (!screen || screen.name === here?.name) return;
        tip = null;
        going = raised = true;
        visited = screen.name === homeName ? "" : screen.name;
        going = false;
        if (!wantBars) settle.restart();
    }
    property bool going: false // they stay up while they change screens, or they would arrive below the edge
    readonly property bool visiting: here !== home
    Timer { id: homeward; interval: 260; onTriggered: { desk.visited = ""; if (!desk.barsHide || desk.wantBars) desk.raised = true; } } // once the bars have gone down
    property string under: "" // the pointer rests at the bottom of this one
    Timer { id: rests; interval: 170; onTriggered: { desk.visit(desk.screens.find(s => s.name === desk.under)); desk.low = true; } }
    property var eye: home // where the shortcuts or a picture of the screen are shown
    property var asked: null // and the question for a password

    // One menu at a time: "start", "control", "find", "jump", "folder", "menu" or "tray".
    property string open: ""
    property bool locked: false // the lock screen covers everything
    signal lock
    // While a password is asked for nothing opens behind it, or the password could end up being typed there.
    property bool asking: false
    onAskingChanged: { if (asking) close(); asked = asking ? near() : null; }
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
    // Apps that go on in the background float beside it in a drop of their own.
    // How much wider than a picture the battery in the right bar is. In threes, so the bar ends on a whole dot of the screen.
    readonly property bool cellSays: Settings.all.barCharge ?? true
    readonly property int cell: !Machine.hasBattery ? 0 : !cellSays ? 9 : Machine.charging ? 24 : 15
    readonly property int trayWide: 268 + cell + (Fold.handy ? 33 : 0) + (Boards.second ? 33 : 0) + (behind.length ? 71 : 0)
    readonly property var behind: Settings.all.trayDrop ?? true ? SystemTray.items.values.slice().sort((a, b) => nameOf(a).localeCompare(nameOf(b))) : []
    function nameOf(app: var): string { return app.title || app.tooltipTitle || app.id }
    property bool typing: false // that keyboard is open
    property var keysOn: home // and on this screen
    onTypingChanged: if (typing) keysOn = near()
    property bool typed: false // it was asked for with its button, so it stays when no text field is in use
    property bool writing: false // in a gadget
    property bool noTyping: false // it was put away by hand, so it stays away until the next text field
    property int keysTop: 0 // where it begins
    readonly property int rise: typing && keysOn === here ? Math.max(0, Math.round((high - keysTop - 78) / 3) * 3) : 0 // what stands on the bars goes up with it

    // The name or preview over a button of the bar: { at, name, icon, windows } or null.
    property var tip: null
    // A mouse that only happens to lie on a button when a menu or the open windows come or go asks for nothing. Once it moves, it does.
    property bool still: false
    property real stillAt: -1
    function rest(): void { tip = null; still = true; stillAt = -1; }
    function moves(x: real): bool {
        if (still && stillAt < 0) stillAt = x;
        if (still && Math.abs(x - stillAt) >= 2) still = false;
        return !still;
    }
    onViewChanged: { leaving = false; rest(); }
    // The volume is showing above the clock, so messages stay above it.
    property bool level: false

    // Where the desktop was clicked with the right button, and on what: { x, y, gadget, icon }.
    property var spot: null
    function askAt(x: real, y: real, gadget: string, icon: var, screen: var): void {
        visit(screen ?? home);
        if (!gadget && !icon && !down && y > high - 84) { ask("bar", wide - x, null); return; } // between the bars it is about them
        close(); spot = { x: x, y: y, gadget: gadget, icon: icon ?? null }; open = "menu" }

    // The app folder that is open: { id, edit, x, y }. Without a y it stands on the bar.
    property var folder: null
    function showFolder(id: string, edit: bool, x: var, y: var): void {
        if (y !== undefined || edit && x === undefined) visit(home); // a tile on the desktop
        const tile = x === undefined && edit ? Shelf.now("folder-" + id) : null; // a new one opens over its tile
        close();
        folder = { id: id, edit: edit, x: tile ? tile.glass.x + tile.glass.width / 2 : x ?? 195, y: tile ? tile.glass.y + tile.glass.height / 2 : y };
        open = "folder";
    }

    // The card of the right bar that is open: { kind, from, app }. kind: net, sound, power, time, bar or app. from: its middle, from the right side.
    property var card: null
    function ask(kind: string, from: real, app: var): void {
        const again = card?.kind === kind && card.app === (app ?? null);
        if (again && (open === "tray" || dropped.name === "tray" && Date.now() - dropped.at < 300)) { close(); return; }
        close();
        card = { kind: kind, from: from, app: app ?? null };
        open = "tray";
    }
    // ---- The keyboard that shows the shortcuts.
    property bool guide: false
    onGuideChanged: if (guide) { eye = near(); close(); leaveView(""); }
    function showGuide(): void { if (!asking && !locked) guide = !guide }

    // ---- A picture of the screen.
    property bool shooting: false
    property bool filming: false // a film of it, not a picture
    function film(): void { if (Film.on) { Film.stop(); return; } if (!shooting) { filming = true; shoot(true); } else filming = !filming; }
    property var boxes: [] // the windows, front first: { x, y, width, height, round }
    property var found: []
    signal shootAll
    Timer { id: framing; interval: 800 }
    Timer { id: calm; interval: 200; onTriggered: desk.frame() }
    function frame(): void { tell(`glos_boxes("${eye?.name ?? ""}")`) }
    function shoot(film: bool): void {
        if (locked || asking) return;
        if (!film && !shooting) filming = false;
        if (shooting) { shootAll(); return; }
        if (framing.running) return;
        eye = near();
        framing.restart(); // it begins once the desktop has told where the windows are
        if (Notices.quit(n => n.shot !== undefined)) calm.restart(); else frame(); // the last picture is not part of the next one
    }

    property bool awake: false // the screen stays on and the computer does not sleep, until somebody says so or signs out

    // The app whose jump list is open, and where its button is: { at, app, windows }.
    property var jump: null

    // ---- The bars step aside for a window that fills the screen, or always when that is chosen.
    property var covers: ({}) // by the name of the screen
    readonly property int covered: covers[here?.name] ?? 0 // 1: a window fills the screen. 2: an app shows a film or a game over everything.
    readonly property bool showing: Object.values(covers).includes(2) // on any screen
    property bool low: false // the pointer is down where the bars are
    property bool tipInUse: false
    property bool raised: true
    readonly property bool barsHide: typing || view === "" && (visiting || covered > 0 || (Settings.all.barHides ?? false))
    readonly property bool wantBars: !typing && (low || open !== "" || view !== "" || tipInUse)
    readonly property bool down: barsHide && !raised
    onWantBarsChanged: { if (wantBars) { settle.stop(); homeward.stop(); raised = true; } else settle.restart() }
    onBarsHideChanged: if (barsHide && !wantBars && !going) raised = false
    Timer { id: settle; interval: 380; onTriggered: { if (desk.barsHide) desk.raised = false; if (desk.visiting) homeward.restart(); } }
    // Only this layer stays in front of an app in real full screen.
    readonly property int layer: covered === 2 ? WlrLayer.Overlay : WlrLayer.Top
    // Over an app the bars are smokier, so their white words stay readable.
    readonly property color barTint: covered === 0 && !hides ? Look.barTint
        : Look.black ? Qt.rgba(6 / 255, 8 / 255, 12 / 255, 0.40)
        : Look.blue ? (Look.night ? Qt.rgba(8 / 255, 34 / 255, 72 / 255, 0.44) : Qt.rgba(0, 70 / 255, 168 / 255, 0.44))
        : Qt.rgba(14 / 255, 18 / 255, 24 / 255, Look.night ? 0.30 : 0.34)

    // ---- The open windows view: "flip" for Flip 3D, "flat" side by side, or "" when it is closed. Settings says which one comes.
    property string view: ""
    property var cards: [] // what the desktop laid out: { address, corners: four points, plane: how the picture stands in the room }
    property var laying: []
    readonly property string viewWay: (Settings.all.openView ?? "flip") === "flat" ? "flat" : "flip"
    function showWindows(style: string): void {
        if (asking) return;
        const way = style === "flip" ? "flip" : "flat";
        close();
        if (view === "") visit(near());
        view = way;
        tell(`glos_view("${way}", {${Windows.inOrder.map(w => `"${Windows.address(w)}"`).join(",")}}, "${here?.name ?? ""}")`);
    }
    property bool leaving: false // the windows are on their way back
    function leaveView(address: string): void { if (view === "") return; leaving = true; tell(address ? `glos_view_end("${address}")` : "glos_view_end()") }

    // ---- The free side of the screen, offered to another window: { x, y, width, height, spot, not } or null.
    property var pick: null

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "custom" || !event.data.startsWith("glos ")) return;
            const [what, ...rest] = event.data.slice(5).split(" ");
            if (what === "covered") desk.covers = Object.assign({}, desk.covers, { [rest[0]]: Number(rest[1]) });
            else if (what === "edge") {
                if (rest[0] === "1" && rest[1] !== desk.here?.name) { desk.low = false; desk.under = rest[1]; rests.restart(); }
                else { rests.stop(); desk.low = rest[0] === "1"; }
            }
            else if (what === "pick") desk.pick = rest[0] === "none" ? null : { spot: rest[0], x: Number(rest[1]), y: Number(rest[2]), width: Number(rest[3]), height: Number(rest[4]), not: rest[5], on: desk.screens.find(s => s.name === rest[6]) ?? desk.home };
            else if (what === "guide") desk.guide = false;
            else if (what === "space") {
                if (desk.asking || desk.locked) return;
                desk.guide = false;
                if (rest[0] === "view") { if (!desk.view) desk.showWindows(desk.viewWay); }
                else if (rest[0] === "clear") { if (desk.view) desk.leaveView(""); else Windows.showDesktop(); }
                else Spaces.go(rest[0], null, false);
            }
            else if (what === "box") {
                if (rest[0] === "none") desk.found = [];
                else if (rest[0] === "all") { desk.boxes = desk.found; if (framing.running) { framing.stop(); desk.shooting = true; } }
                else { const [x, y, width, height, round] = rest.map(Number); desk.found.push({ x: x, y: y, width: width, height: height, round: round }); }
            }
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
    readonly property bool light: Machine.saving || (Settings.all.glassLight ?? true) && !Machine.fast && Machine.hasBattery && Machine.battery.state === UPowerDeviceState.Discharging
    onSmoothChanged: tell(`glos_ease(${smooth}, ${light})`)
    onLightChanged: tell(`glos_ease(${smooth}, ${light})`)
    Component.onCompleted: tell(`glos_hides(${hides}); glos_ease(${smooth}, ${light}); glos_home("${homeName}"); glos_hello()`)

    // A finger on the button of an open menu closes that menu before the button hears of it. Then it should not open again.
    property var dropped: ({ name: "", at: 0 })
    function drop(): void { dropped = { name: open, at: Date.now() }; close() }
    function toggle(name: string): void { if (open === "" && dropped.name === name && Date.now() - dropped.at < 300) return; if (open !== name) visit(near()); open = open === name ? "" : name }
    function close(): void { open = ""; pick = null }
    function find(text: string): void { if (open === "") visit(near()); wanted = text; open = "find" }
    onOpenChanged: { if (asking && open !== "") { open = ""; return; } rest(); if (open !== "") { pick = null; guide = false; leaveView("") } if (open !== "find") { wanted = ""; carrying = false; } }

    function power(what: string): void {
        close();
        if (what === "lock") { lock(); return; }
        const does = { off: ["systemctl", "poweroff"], restart: ["systemctl", "reboot"], sleep: ["systemctl", "suspend"], out: ["hyprctl", "dispatch", "hl.dsp.exit()"] };
        if (what === "sleep") { drowse(); Quickshell.execDetached(does.sleep); } else Sounds.leave(does[what]);
    }

    // Hyprland's own words, for what Quickshell has no button for.
    function tell(lua: string): void { Quickshell.execDetached(["hyprctl", "eval", lua]) }
    function opening(name: string): void { tell(`glos_opening("${name.replace(/[^\w.-]/g, "")}")`) } // its window may come forward when it asks

    GlobalShortcut { appid: "glos"; name: "start"; description: "Open the start menu"; onReleased: desk.toggle("start") } // the key alone, so on letting go
    GlobalShortcut { appid: "glos"; name: "find"; description: "Search"; onPressed: desk.toggle("find") }
    GlobalShortcut { appid: "glos"; name: "control"; description: "Open the Control Centre"; onPressed: desk.toggle("control") }
    // ---- The power button: pressed, or held for a second. One press can come from two places at once, and from some only
    // as a short tap, so letting go counts when all are up and nothing follows for a moment.
    readonly property var button: ({ tap: Settings.all.powerKey ?? (Machine.virtual ? "off" : "sleep"), hold: Settings.all.powerHold ?? "off" })
    property int fingers: 0
    property double since: 0
    property bool spent: false // this press has done something
    property bool soon: false // the screen goes off once the button is let go, as letting go would light it again
    property bool asleep: false // or falling asleep
    property double woke: 0 // the press that wakes the computer, or lights the screen, does nothing else
    property bool dark: false // the screen is off
    readonly property bool holding: ripen.running
    signal darken()
    signal drowse() // it is about to sleep
    onDarkChanged: if (!dark) woke = Math.max(woke, Date.now() - 3000)
    function pushed(): void {
        const now = Date.now();
        if (now - since > 15000) fingers = 0; // the end of that press was never told, as when the computer slept
        if (++fingers > 1) return;
        brief.stop();
        since = now;
        spent = dark || now - woke < 4000;
        if (!spent && button.hold !== "none") ripen.restart();
    }
    function letGo(): void {
        if (!fingers || --fingers) return;
        const real = Date.now() - since > 90;
        if (Settings.all.powerTells !== true && Settings.all.powerTells !== real) Settings.set("powerTells", real); // whether this computer says how long
        ripen.stop();
        if (soon) { soon = false; darken(); }
        if (!spent) brief.restart();
    }
    function acts(what: string): void {
        if (spent) return;
        spent = true;
        if (dark || Date.now() - woke < 4000) return;
        if (what === "dark") { if (fingers) soon = true; else darken(); } else if (what !== "none") power(what);
    }
    Timer { id: ripen; interval: 1000; onTriggered: desk.acts(desk.button.hold) }
    Timer { id: brief; interval: 250; onTriggered: desk.acts(desk.button.tap) }
    GlobalShortcut { appid: "glos"; name: "power"; description: "The power button"; onPressed: desk.pushed(); onReleased: desk.letGo() }
    GlobalShortcut { appid: "glos"; name: "brighter"; description: "Brighter screen"; onPressed: Machine.stepBrightness(1) }
    GlobalShortcut { appid: "glos"; name: "dimmer"; description: "Darker screen"; onPressed: Machine.stepBrightness(-1) }
    GlobalShortcut { appid: "glos"; name: "keys-brighter"; description: "Brighter keys"; onPressed: KeyLight.go(1) }
    GlobalShortcut { appid: "glos"; name: "keys-dimmer"; description: "Darker keys"; onPressed: KeyLight.go(-1) }
    GlobalShortcut { appid: "glos"; name: "keys-light"; description: "Light under the keys"; onPressed: KeyLight.turn() }
    GlobalShortcut { appid: "glos"; name: "lock"; description: "Lock the screen"; onPressed: desk.lock() }
    GlobalShortcut { appid: "glos"; name: "desktop"; description: "Show the desktop"; onPressed: Windows.showDesktop() }
    GlobalShortcut { appid: "glos"; name: "windows"; description: "Show the open windows"; onPressed: {
        if (!desk.view) { desk.stepped = false; desk.winDown = true; desk.showWindows(desk.viewWay); }
        else if (desk.winDown) { desk.stepped = true; desk.step(); }
        else desk.leaveView(desk.view === "flip" ? "front" : "");
    } }
    // Windows + Tab opens it, and it stays. Whoever keeps the Windows key down and presses Tab again goes on to the next window, and has it on letting go.
    property bool winDown: false
    property bool stepped: false
    signal step
    signal choose
    GlobalShortcut { appid: "glos"; name: "windows-up"; description: "The Windows key was let go"; onReleased: { if (desk.winDown && desk.stepped && desk.view) desk.choose(); desk.winDown = desk.stepped = false; } }

    property bool clipFaces: false // that menu shows the emoji
    function showClips(faces: bool): void { if (open === "clips" && clipFaces === faces) { close(); return; } clipFaces = faces; if (open !== "clips") toggle("clips"); }
    GlobalShortcut { appid: "glos"; name: "film"; description: "Record the screen"; onPressed: desk.film() }
    GlobalShortcut { appid: "glos"; name: "clips"; description: "What was copied lately"; onPressed: desk.showClips(false) }
    GlobalShortcut { appid: "glos"; name: "emoji"; description: "Write an emoji"; onPressed: desk.showClips(true) }
    GlobalShortcut { appid: "glos"; name: "aloud"; description: "Read the selected words aloud"; onPressed: Quickshell.execDetached(["/usr/lib/glos/glos-aloud", "say"]) }
    GlobalShortcut { appid: "glos"; name: "ease"; description: "Open Accessibility"; onPressed: Apps.settings("Accessibility") }
    GlobalShortcut { appid: "glos"; name: "tongue"; description: "Type on the other keyboard"; onPressed: Boards.swap() }
    GlobalShortcut { appid: "glos"; name: "play"; description: "Play or pause"; onPressed: Music.use("play") }
    GlobalShortcut { appid: "glos"; name: "stop"; description: "Stop the music"; onPressed: Music.use("stop") }
    GlobalShortcut { appid: "glos"; name: "next"; description: "Next song"; onPressed: Music.use("next") }
    GlobalShortcut { appid: "glos"; name: "back"; description: "Previous song"; onPressed: Music.use("back") }
    GlobalShortcut { appid: "glos"; name: "guide"; description: "Show the shortcuts"; onPressed: desk.showGuide() }
    GlobalShortcut { appid: "glos"; name: "shoot"; description: "Take a picture of the screen"; onPressed: desk.shoot(false) }

    // The same for scripts: qs -p /usr/share/glos/shell ipc call desk toggle start
    IpcHandler {
        target: "desk"
        function toggle(name: string): void { desk.toggle(name) }
        function find(text: string): void { desk.find(text) }
        function clips(faces: bool): void { desk.showClips(faces) }
        function windows(way: string): void { desk.showWindows(way) }
        function close(): void { desk.close() }
        function lock(): void { desk.lock() }
        function guide(): void { desk.showGuide() }
        function moved(): void { When.moved() } // to another time zone
        function shoot(): void { desk.shoot(false) }
        function film(): void { desk.film() }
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
