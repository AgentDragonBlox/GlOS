import GlOS
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland

// Rest: the screen goes off after a while, then the computer sleeps, and coming back asks for the password.
Scope {
    id: nap
    readonly property real dark: Settings.all.screenOff ?? (Machine.virtual ? 0 : 10) // minutes, 0 is never
    readonly property real sleep: Settings.all.sleepAfter ?? (Machine.virtual ? 0 : 30)
    readonly property bool ask: Settings.all.lockBack ?? true

    function screens(on: bool): void { Desk.dark = !on; Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.dpms({ action = "${on ? "on" : "off"}" })`]) }

    // A timer whose length changes while it runs never goes off, so each length gets a new one.
    component Away: Variants {
        id: away
        property real minutes
        signal reached
        model: minutes > 0 ? [minutes] : []
        IdleMonitor {
            required property real modelData
            timeout: modelData * 60
            onIsIdleChanged: if (isIdle) away.reached()
        }
    }
    // Nobody touches the keys during a film, or a game with a controller.
    readonly property bool watching: (Desk.covered === 2 || Desk.awake) && !Desk.locked
    Away { minutes: nap.watching ? 0 : nap.dark; onReached: { if (nap.ask) Desk.lock(); blank.restart(); } }
    Away { minutes: nap.watching ? 0 : nap.sleep; onReached: Desk.power("sleep") }
    Away { minutes: Desk.locked && !Machine.virtual ? 0.75 : 0; onReached: nap.screens(false) } // locked by hand: nobody needs to see it for long
    IdleMonitor { enabled: Desk.dark && !Desk.asleep; timeout: 1; respectInhibitors: false; onIsIdleChanged: if (!isIdle) Desk.dark = false } // somebody touched something: Hyprland lights the screen
    Connections { target: Desk; function onDarken() { if (nap.ask) Desk.lock(); blank.restart(); } }
    Timer { id: blank; interval: 900; onTriggered: nap.screens(false) }

    // ---- To sleep: dark at once, and it stays dark. Linux takes a few seconds, and the finger on the power button may be one that opens the lock.
    Connections { target: Desk; function onDrowse() { nap.rest(); never.restart(); } }
    function rest(): void {
        if (Desk.asleep) return;
        Desk.asleep = true;
        Desk.tell("glos_dark(true)");
        if (!ask || Desk.locked) { screens(false); return; }
        Desk.lock(); blank.restart();
    }
    function wake(): void { never.stop(); blank.stop(); Desk.asleep = false; Desk.woke = Date.now(); Desk.tell("glos_dark(false)"); screens(true); }
    Timer { id: never; interval: 5000; onTriggered: nap.wake() } // something kept it from sleeping

    // ---- The computer waits with falling asleep until the lock is really on, so nobody sees the desktop when it wakes.
    Process {
        id: wait
        running: true
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=GlOS", "--why=Locks the screen first", "cat"] // ends together with the desktop
        stdinEnabled: true
    }
    Connections { target: Desk; function onLockedChanged() { if (Desk.locked && Desk.asleep) { blank.stop(); nap.screens(false); } if (Desk.locked && late.running) { late.stop(); gone.restart(); } } }
    Timer { id: gone; interval: 250; onTriggered: wait.running = false } // the screen needs a moment to go off
    Timer { id: late; interval: 3000; onTriggered: wait.running = false }
    Process {
        running: true
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"]
        stdout: SplitParser {
            onRead: line => {
                if (/PrepareForSleep \(true/.test(line)) {
                    never.stop(); nap.rest();
                    if (!nap.ask || Desk.locked) { gone.restart(); return; }
                    late.start();
                } else if (/PrepareForSleep \(false/.test(line)) {
                    late.stop(); wait.running = true; nap.wake();
                } else if (/login1\.Session\.Lock \(\)/.test(line)) Desk.lock();
            }
        }
    }

    // ---- Battery: saves power when it runs low, goes back to what it was with the charger in, and sleeps before it is empty.
    readonly property var before: Settings.all.powerBefore ?? null // kept in the settings: it may be charged while it is off
    readonly property bool low: Machine.hasBattery && !Machine.charging && Machine.charge <= 20 && (Settings.all.saveLow ?? true)
    onLowChanged: Qt.callLater(follow) // the settings change in it, and this hangs on them
    function follow(): void {
        if (low && PowerProfiles.profile !== PowerProfile.PowerSaver) { Settings.set("powerBefore", PowerProfiles.profile); PowerProfiles.profile = PowerProfile.PowerSaver; }
        else if (!low) ease();
    }
    function ease(): void { if (before === null) return; if (PowerProfiles.profile === PowerProfile.PowerSaver) PowerProfiles.profile = before; Settings.set("powerBefore", null); }
    Timer { interval: 6000; running: true; onTriggered: if (!nap.low) nap.ease() }
    // Saver also dims the screen, and gives back what was taken unless somebody has changed it since.
    readonly property bool dims: Machine.saving && Machine.backlight
    onDimsChanged: if (!settle.running) Qt.callLater(dim)
    Timer { id: settle; interval: 6000; running: true; onTriggered: nap.dim() } // the mode is not known at once
    function dim(): void {
        const was = Settings.all.saverLamp ?? null;
        if (dims && was === null && Machine.lamp > 10) { const to = Math.round(Machine.lamp * 0.7); Settings.set("saverLamp", [Machine.lamp, to]); Machine.setBrightness(to, true); }
        else if (!Machine.saving && was !== null) { if (Math.abs(Machine.lamp - was[1]) < 3) Machine.setBrightness(was[0], true); Settings.set("saverLamp", null); }
    }
    readonly property bool empty: Machine.hasBattery && !Machine.charging && Machine.charge <= 3 && Machine.charge > 0
    onEmptyChanged: if (empty) last.restart(); else last.stop() // Keeper says so
    Timer { id: last; interval: 20000; onTriggered: Desk.power("sleep") }
}
