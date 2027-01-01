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
    IdleMonitor { enabled: Desk.dark; timeout: 1; respectInhibitors: false; onIsIdleChanged: if (!isIdle) Desk.dark = false } // somebody touched something: Hyprland lights the screen
    Connections { target: Desk; function onDarken() { if (nap.ask) Desk.lock(); blank.restart(); } }
    Timer { id: blank; interval: 900; onTriggered: nap.screens(false) }

    // ---- The computer waits with falling asleep until the lock is really on, so nobody sees the desktop when it wakes.
    Process {
        id: wait
        running: true
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=GlOS", "--why=Locks the screen first", "cat"] // ends together with the desktop
        stdinEnabled: true
    }
    Connections { target: Desk; function onLockedChanged() { if (Desk.locked && late.running) { late.stop(); wait.running = false; } } }
    Timer { id: late; interval: 3000; onTriggered: wait.running = false }
    Process {
        running: true
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"]
        stdout: SplitParser {
            onRead: line => {
                if (/PrepareForSleep \(true/.test(line)) {
                    Desk.asleep = true;
                    if (!nap.ask || Desk.locked) { wait.running = false; return; }
                    late.start(); Desk.lock();
                } else if (/PrepareForSleep \(false/.test(line)) {
                    Desk.asleep = false; Desk.woke = Date.now(); late.stop(); wait.running = true; nap.screens(true);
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
    readonly property bool empty: Machine.hasBattery && !Machine.charging && Machine.charge <= 3 && Machine.charge > 0
    onEmptyChanged: if (empty) last.restart(); else last.stop() // Keeper says so
    Timer { id: last; interval: 20000; onTriggered: Desk.power("sleep") }
}
