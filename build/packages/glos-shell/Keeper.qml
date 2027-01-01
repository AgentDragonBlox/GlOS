import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower

// Carries out what the person chose, for the parts that need someone to keep at it. It runs once, with the desktop.
Scope {
    id: keeper

    // ---- Night light, and dimming in the picture for screens without a backlight: one small program, only when needed.
    readonly property bool tinted: Machine.warm || Machine.soft < 100
    Connections {
        target: Machine
        function onWarmChanged() { tintPace.restart() }
        function onSoftChanged() { if (!tintPace.running) tintPace.start() }
        function onTiledChanged() { Desk.tell(`glos_tile(${Machine.tiled})`) }
        function onChargeChanged() { charge.restart() }
        function onChargingChanged() { charge.restart() }
        function onHasBatteryChanged() { charge.restart() }
    }
    Timer {
        id: tintPace
        running: true
        interval: 40
        onTriggered: {
            if (!keeper.tinted) { tint.running = false; return; }
            const heat = Machine.warm ? 3800 : 6500;
            if (tint.running) {
                Quickshell.execDetached(["sh", "-c", `hyprctl hyprsunset temperature ${heat}; hyprctl hyprsunset gamma ${Machine.soft}`]);
            } else {
                tint.command = ["hyprsunset", "-t", String(heat), "-g", String(Machine.soft)];
                tint.running = true;
            }
        }
    }
    Process { id: tint }

    // ---- Other apps are light by day and dark by night too, and their letters as large as ours.
    readonly property var looks: ["/usr/lib/glos/glos-looks", Settings.all.night ? "night" : "day", String(Settings.all.textSize ?? 100), String(Math.round((Hyprland.focusedMonitor?.scale ?? 1) * 100)), Settings.all.buttons ?? "glass"]
    onLooksChanged: looksPace.restart()
    Timer { id: looksPace; running: true; interval: 250; onTriggered: Quickshell.execDetached(keeper.looks) }

    // ---- The sign-in screen looks like the person who signs in.
    readonly property var self: ["/usr/lib/glos/glos-people", "show", Look.glass, String(Look.night), Settings.all.keyboard ?? "us", Settings.all.face ?? "", Settings.all.wallpaper ?? ""]
    onSelfChanged: selfPace.restart()
    onQuickChanged: Quickshell.execDetached(["/usr/lib/glos/glos-people", "quick", String(quick)])
    readonly property bool quick: Settings.all.quickSignIn ?? true
    Timer { id: selfPace; running: true; interval: 1500; onTriggered: { Quickshell.execDetached(keeper.self); Fingers.look(); } }

    // ---- Battery: a word at 15%. At 5%, and just before the computer sleeps, it also shows over a full screen and stays until the charger is in.
    property int warned: 100
    property var plea: null // the message about it
    Timer { id: charge; running: true; interval: 500; onTriggered: keeper.lowBattery() } // at the start, the charge is known before the charger is
    function lowBattery(): void {
        const plugged = !Machine.hasBattery || Machine.charging;
        const level = plugged ? 100 : [3, 5, 15].find(l => Machine.charge <= l && (l > 3 || Machine.charge > 0)) ?? 100;
        if (plugged) warned = 100;
        else if (level >= warned) return;
        if (plea) { Notices.drop(plea); plea = null; }
        if (level === 100) return;
        warned = level;
        plea = level === 3 ? { title: "The battery is empty", text: "The computer sleeps in a moment. Plug in the charger." } : { title: "Battery is low: " + Machine.charge + "%", text: level === 5 ? "Plug in the charger now." : "Plug in the charger soon." };
        Object.assign(plea, { icon: "", glyph: "bat", actions: [], urgent: level < 15, sound: level < 15 ? "battery-low" : "battery", stay: 6000 });
        Notices.add(plea);
    }

    // ---- Sounds: a welcome, once for each time somebody signs in, and the charger going in and out.
    property int waits: Quickshell.env("GLOS_FRESH") === "yes" ? 30 : 0 // right after the computer starts, the speakers may come later than the desktop
    Timer { interval: 200; repeat: true; running: keeper.waits > 0; onTriggered: if (Machine.speaker) { keeper.waits = 0; Sounds.welcome(); } else keeper.waits-- }
    Timer { id: known; interval: 3000; running: true } // what is found at the start is not a change
    Connections { target: UPower; function onOnBatteryChanged() { if (!known.running) Sounds.play(UPower.onBattery ? "plug-out" : "plug-in") } }

    // ---- A new screen size that nobody said yes to, with Settings gone or the computer switched off, goes back.
    readonly property string tried: Settings.all.screenTry || "" // until when, and what was chosen before
    Timer {
        interval: 1000; repeat: true; running: keeper.tried !== ""
        onTriggered: {
            const [by, main, way, screens] = keeper.tried.split("~");
            if (Date.now() / 1000 < Number(by)) return;
            Settings.set("screenTry", "");
            if (screens !== undefined) { Settings.set("mainScreen", main); Settings.set("screenWay", way); Settings.set("screens", screens); }
        }
    }

    // ---- Light by day and dark by night. It acts only when the sun comes up or goes down, so a change by hand stays until then.
    readonly property bool sun: Settings.all.followSun ?? false
    property var wasUp: null
    function look(): void {
        if (!sun) { wasUp = null; return; }
        const up = isUp(new Date());
        if (up !== wasUp) { wasUp = up; Settings.set("night", !up); }
    }
    // With a town for the weather gadget the real sun is known; without one, day is from 7 to 19.
    function isUp(now: var): bool {
        if (!Weather.spot) return now.getHours() >= 7 && now.getHours() < 19;
        const rad = Math.PI / 180, days = now.getTime() / 86400000 - 10957.5;
        const m = (357.529 + 0.98560028 * days) * rad;
        const l = (280.459 + 0.98564736 * days + 1.915 * Math.sin(m) + 0.02 * Math.sin(2 * m)) * rad;
        const tilt = 23.439 * rad, dec = Math.asin(Math.sin(tilt) * Math.sin(l)), ra = Math.atan2(Math.cos(tilt) * Math.sin(l), Math.cos(l));
        const turn = (280.46062 + 360.98564737 * days + Number(Weather.spot[1])) * rad - ra, lat = Weather.spot[0] * rad;
        return Math.asin(Math.sin(lat) * Math.sin(dec) + Math.cos(lat) * Math.cos(dec) * Math.cos(turn)) > -0.833 * rad;
    }
    onSunChanged: Qt.callLater(look)
    Timer { interval: 60000; repeat: true; running: keeper.sun; triggeredOnStart: true; onTriggered: keeper.look() }

    // ---- Text size for the apps that follow the GNOME setting, and dark or light for all of them.
    readonly property real textSize: (Settings.all.textSize ?? 100) / 100
    onTextSizeChanged: others.restart()
    readonly property bool night: Look.night
    onNightChanged: others.restart()
    Timer {
        id: others
        running: true
        interval: 400
        onTriggered: Quickshell.execDetached(["sh", "-c", `gsettings set org.gnome.desktop.interface text-scaling-factor ${keeper.textSize.toFixed(2)}; gsettings set org.gnome.desktop.interface color-scheme ${keeper.night ? "prefer-dark" : "default"}`])
    }

    // ---- Mouse, keyboard and screen
    readonly property string hands: [Settings.all.pointerSpeed ?? 50, Settings.all.tapClick ?? true, Settings.all.naturalScroll ?? false, `"${(Settings.all.keyboard ? Boards.now : "").replace(/[^\w:-]/g, "")}"`, Settings.all.padScroll ?? true, Settings.all.padSpeed ?? 50, Settings.all.tapDrag ?? false].join(", ")
    onHandsChanged: Desk.tell(`glos_hands(${hands})`)
    readonly property string screen: ["mainScreen", "screenWay", "screens", "screenMode"].map(k => `"${(Settings.all[k] ?? "").replace(/[^\w .|;@-]/g, "")}"`).join(", ") + `, ${Number(Settings.all.screenSize ?? 1) || 1}`
    onScreenChanged: Desk.tell(`glos_screen(${screen})`)

    readonly property string ease: [Settings.all.stickyKeys ?? false, `"${(Settings.all.heldKeys ?? "").replace(/\W/g, "")}"`, Settings.all.lessMotion ?? false, `"${(Settings.all.colours ?? "").replace(/\W/g, "")}"`, Number(Settings.all.pointerSize ?? 24) || 24].join(", ")
    onEaseChanged: Desk.tell(`glos_ease_of_use(${ease})`)
    readonly property string hdr: String(Settings.all.hdr ?? "").replace(/[^\w;-]/g, "")
    onHdrChanged: Desk.tell(`glos_hdr("${hdr}")`)
    readonly property int pointer: Settings.all.pointerSize ?? 24
    Component.onCompleted: if (pointer !== 24) Desk.tell(`glos_ease_of_use(${ease})`)
    onPointerChanged: Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "cursor-size", String(pointer)])
    Connections {
        target: Phones
        function onCame(path, from) {
            if (!path.startsWith("/")) return; // a link opens by itself
            const show = () => { Desk.close(); Quickshell.execDetached(["glos-files", "--show", path]); };
            Notices.add({ title: path.split("/").pop(), text: "From " + from + ".", icon: "files", stay: 8000, go: show, actions: [{ text: "Show", invoke: show }] });
        }
    }
    // The link with phones, for as long as it is switched on. One that was started by something else ends first.
    Process { running: Phones.on; command: ["sh", "-c", "pkill -u \"$(id -u)\" -x kdeconnectd; exec kdeconnectd"] }
    // The screen reader, for as long as it is wanted.
    Process { id: reader; running: Settings.all.reads ?? false; command: ["/usr/lib/glos/glos-aloud", "reader"] }

    // The first screen of a computer keeps the taskbar when more are plugged in later.
    Timer { interval: 4000; running: !Settings.all.mainScreen && Screens.all.length === 1 && Screens.home.name !== "FALLBACK"; onTriggered: Settings.set("mainScreen", Screens.home.name) }

    // ---- Which side of the screen is up. Fold turns the picture by itself; it only has to be there.
    readonly property int way: Fold.way

    // ---- The second copy of the person's files, once a day when its drive is there. glos-backup knows whether it is time.
    Timer { id: copying; interval: 60000; repeat: true; running: Backup.drive !== ""; onTriggered: { interval = 1800000; if (!Machine.hasBattery || Machine.charging || Machine.charge > 25) Quickshell.execDetached(["/usr/lib/glos/glos-backup", "run"]); } }
    function plugged(): void { if (Backup.drive !== "") { copying.interval = 5000; copying.restart(); } }
    property bool reminded: false
    Connections {
        target: Backup
        function onStateChanged() {
            const go = () => Apps.settings("Backup"), note = (title, text, urgent) => Notices.add({ title: title, text: text, picture: "icons/set-shield.png", actions: [{ text: "Open", invoke: go }], urgent: urgent, stay: 10000, go: go });
            if (Backup.state === "full") note("The backup drive is full", "It needs " + Backup.words + " GB more.", true);
            else if (Backup.state === "failed") note("The backup did not finish", Backup.words, true);
            else if (Backup.state === "stopped" && !Backup.at) note("The backup stopped", "The drive was taken out. It goes on when the drive is back.", false);
        }
        function onLastChanged() {
            if (keeper.reminded || !Backup.last || Date.now() / 1000 - Backup.last < 14 * 86400) return;
            keeper.reminded = true;
            Notices.add({ title: "No backup for " + Math.floor((Date.now() / 1000 - Backup.last) / 86400) + " days", text: "Plug in \u201c" + Backup.name + "\u201d.", picture: "icons/set-shield.png", actions: [], urgent: false, stay: 10000, go: () => Apps.settings("Backup") });
        }
    }

    // ---- Updates: a look at every start, and once a week while the computer stays on. What closes security holes is looked for
    // every day, by glos-days guard, and a find comes here through Updates.
    readonly property bool seeks: Settings.all.updateLook !== false && !Copies.now && !Copies.restart && Updates.state !== "restart"
    property bool sought: false // since it was started
    property int seeking: 0 // how often without an answer
    FileView { id: start; path: "/proc/sys/kernel/random/boot_id"; blockLoading: true }
    Timer {
        interval: keeper.sought || keeper.seeking > 4 ? 1800000 : 60000; repeat: true
        running: keeper.seeks
        onTriggered: {
            const fresh = Settings.all.checkedStart === start.text().trim() && Date.now() - (Settings.all.checkedAt ?? 0) < 7 * 86400000;
            if (fresh) { keeper.sought = true; return; }
            if (Machine.online) { keeper.seeking++; Updates.check(); } // tried again a minute later, and after five times less often
        }
    }
    property var offer: null // the message about it, which goes once there is nothing left to do
    function offered(notice: var): void { if (offer) Notices.drop(offer); if (notice) Notices.add(notice); offer = notice; }
    readonly property bool settled: Updates.state === "installing" || Updates.state === "restart" || !(Settings.all.updatesReady > 0) // Settings may have installed it
    onSettledChanged: if (settled) offered(null)
    Connections {
        target: Updates
        // Once for every new version. A security update that matters stays until somebody deals with it, also over a full screen.
        function onFound() {
            const holes = Updates.level + " " + Updates.repairs.join(" "), strong = Updates.level === "critical" || Updates.level === "important";
            const install = { text: "Install", invoke: () => Updates.install() }, go = () => Apps.settings("Updates");
            if (strong && Settings.all.toldHoles !== holes)
                keeper.offered({ title: Updates.level === "critical" ? "Critical security update" : "Important security update", text: "For " + Updates.repaired() + ". Install it soon.", picture: "icons/set-shield.png", actions: [install], urgent: true, stay: 0, go: go });
            else if (Settings.all.toldDay !== Updates.day)
                keeper.offered({ title: "Update available", text: "", icon: "settings", actions: [install], urgent: false, stay: 10000, go: go });
            Settings.set("toldDay", Updates.day);
            if (strong) Settings.set("toldHoles", holes);
        }
        function onGuarded(restart) {
            Notices.add({ title: "Security update installed", text: restart ? "Restart when it suits you, to use it." : "", picture: "icons/set-shield.png", actions: restart ? [{ text: "Restart", invoke: () => Copies.startAgain() }] : [], urgent: restart, stay: 10000, go: () => Apps.settings("Updates") });
        }
    }
    Timer { interval: 2000; running: true; onTriggered: Quickshell.execDetached(["/usr/lib/glos/glos-starts", "run"]) } // what opens by itself, once in a session. The tray is there by now.
    Process { id: installed; property bool yes: false; running: !Settings.all.offeredApps; command: ["test", "!", "-d", "/run/glos-live"]; onExited: code => yes = code === 0 } // not while trying GlOS from a stick
    // The App store has its list before anybody opens it the first time.
    Process { id: store; property bool has: false; command: ["/usr/lib/glos/glos-store", "ready"]; onExited: code => has = code === 0 }
    Timer { interval: 15000; repeat: true; running: !store.has && Machine.online && Machine.wires; onTriggered: { interval = 300000; store.running = true; } }
    // Once for each person, a while after they first signed in and when there is internet: which apps would they like?
    Timer {
        interval: 25000; repeat: true
        running: !Settings.all.offeredApps && !Desk.locked && installed.yes
        onTriggered: {
            if (!Machine.online || Desk.open || Notices.quiet) return;
            Settings.set("offeredApps", true);
            Notices.add({ title: "Choose your apps", text: "Office, music, chat and more.", icon: "store", stay: 15000, go: () => Apps.settings("Picks"), actions: [{ text: "Choose", invoke: () => Apps.settings("Picks") }] });
        }
    }
    readonly property bool trying: Copies.now > 0 && !Copies.restart // named here so the list is there in time
    Timer { // once, when the desktop is up
        interval: 3000; running: true
        onTriggered: { if (keeper.trying) Notices.tell("You are trying an earlier version", "Keep it in Settings, Updates, or restart for the newest one.", "settings", "") }
    }
}
