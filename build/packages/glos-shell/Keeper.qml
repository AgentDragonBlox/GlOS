import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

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
        function onChargeChanged() { keeper.lowBattery() }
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
    Timer { id: selfPace; running: true; interval: 1500; onTriggered: { Quickshell.execDetached(keeper.self); Fingers.look(); } }

    // ---- Battery
    property int warned: 100
    function lowBattery(): void {
        if (!Machine.hasBattery || Machine.charging) { warned = 100; return; }
        for (const level of [5, 15])
            if (Machine.charge <= level && warned > level) {
                warned = level;
                Notices.tell("Battery is low: " + Machine.charge + "%", "Plug in the charger soon.", "", "bat");
                break;
            }
    }

    // ---- A new screen size that nobody said yes to, with Settings gone or the computer switched off, goes back.
    readonly property string tried: Settings.all.screenTry || "" // size, mode, and until when
    Timer {
        interval: 1000; repeat: true; running: keeper.tried !== ""
        onTriggered: {
            const [size, mode, by] = keeper.tried.split("|");
            if (Date.now() / 1000 < Number(by)) return;
            Settings.set("screenTry", ""); Settings.set("screenSize", Number(size) || 1); Settings.set("screenMode", mode ?? "");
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
    readonly property string hands: [Settings.all.pointerSpeed ?? 50, Settings.all.tapClick ?? true, Settings.all.naturalScroll ?? false, `"${(Settings.all.keyboard ?? "").replace(/[^\w:-]/g, "")}"`].join(", ")
    onHandsChanged: Desk.tell(`glos_hands(${hands})`)
    readonly property string screen: `"${(Settings.all.screenMode ?? "").replace(/[^\dx@.]/g, "")}", ${Number(Settings.all.screenSize ?? 1) || 1}`
    onScreenChanged: Desk.tell(`glos_screen(${screen})`)

    // ---- Which side of the screen is up. Fold turns the picture by itself; it only has to be there.
    readonly property int way: Fold.way

    // ---- Updates: one look a day.
    Timer {
        interval: 3600000; repeat: true
        running: true
        onTriggered: if (Settings.all.updateLook !== false && !Copies.now && !Copies.restart && Updates.state !== "restart" && Date.now() - (Settings.all.checkedAt ?? 0) > 86400000) Updates.check()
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
    readonly property bool trying: Copies.now > 0 && !Copies.restart // named here so the list is there in time
    Timer { // once, when the desktop is up
        interval: 3000; running: true
        onTriggered: { if (keeper.trying) Notices.tell("You are trying an earlier version", "Keep it in Settings, Updates, or restart for the newest one.", "settings", "") }
    }
}
