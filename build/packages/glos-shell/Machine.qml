pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower

// The computer itself: sound, connections, battery and screen, in plain words.
Singleton {
    id: machine

    // ---- Sound
    readonly property var speaker: Pipewire.defaultAudioSink
    readonly property int volume: Math.round((speaker?.audio?.volume ?? 0) * 100)
    readonly property bool muted: speaker?.audio?.muted ?? false
    readonly property bool silent: muted || volume === 0
    PwObjectTracker { objects: [machine.speaker] }
    function setVolume(value: real): void {
        if (!speaker?.audio) return;
        speaker.audio.muted = false;
        speaker.audio.volume = Math.max(0, Math.min(100, value)) / 100;
    }
    function mute(): void { if (speaker?.audio) speaker.audio.muted = !speaker.audio.muted }
    // Where sound can play, and what can listen.
    readonly property var speakers: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var ears: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream && !(n.name ?? "").endsWith(".monitor"))
    readonly property var ear: Pipewire.defaultAudioSource
    readonly property int earVolume: Math.round((ear?.audio?.volume ?? 0) * 100)
    readonly property bool deaf: ears.length > 0 && ears.every(e => e.audio.muted)
    // Programs that are listening right now.
    readonly property var listeners: Pipewire.nodes.values.filter(n => n.isStream && n.type === PwNodeType.AudioInStream).map(n => n.properties["application.name"] ?? n.description ?? n.name)
    PwObjectTracker { objects: [machine.ear, ...machine.speakers, ...machine.ears] }
    function playThrough(node: var): void { Pipewire.preferredDefaultAudioSink = node }
    function setEar(value: real): void { if (ear?.audio) ear.audio.volume = Math.max(0, Math.min(100, value)) / 100 }
    function setDeaf(on: bool): void { for (const e of ears) e.audio.muted = on }
    function nameOf(node: var): string { return node?.nickname || node?.description || node?.name || "" }

    // The maker's name says little: what it is, unless there are two of a kind.
    function plain(node: var): string {
        const said = (node?.name ?? "") + (node?.description ?? "");
        if ((node?.name ?? "").startsWith("bluez") || speakers.length > 2) return nameOf(node);
        return /head|buds/i.test(said) ? "Headphones" : /hdmi|displayport/i.test(said) ? "Screen" : "Speakers";
    }

    // ---- Internet
    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var cable: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property var network: wifi?.networks.values.find(n => n.connected) ?? null
    readonly property bool wifiOn: wifi !== null && Networking.wifiEnabled
    readonly property bool online: network !== null || cable !== null
    readonly property int signal: bars(network)
    function bars(network: var): int { return !network ? 0 : network.signalStrength > 0.7 ? 4 : network.signalStrength > 0.5 ? 3 : network.signalStrength > 0.3 ? 2 : 1 }
    // Looking around costs battery: only while someone looks at the list.
    property bool lists: false
    property bool listsToo: false
    Binding { target: machine.wifi; property: "scannerEnabled"; value: machine.lists || machine.listsToo; when: machine.wifi !== null }
    function join(net: var, password = ""): void {
        if (Settings.all.wifiKept !== net.name) Settings.set("wifiKept", net.name); // one that the person takes although it is weak is not left for a stronger one: see Roam
        if (password) net.connectWithPsk(password); else net.connect();
    }
    function isOpen(network: var): bool { return network.security === WifiSecurityType.Open || network.security === WifiSecurityType.Owe }
    readonly property bool wires: Networking.connectivity === NetworkConnectivity.Full || !Networking.canCheckConnectivity // the internet answers
    readonly property bool flight: !wifiOn && !bluetoothOn
    function setFlight(on: bool): void { if (wifi) Networking.wifiEnabled = !on; if (radio) radio.enabled = !on }
    function flipWifi(): void { Networking.wifiEnabled = !Networking.wifiEnabled }

    // ---- Bluetooth
    readonly property var radio: Bluetooth.defaultAdapter
    readonly property bool bluetoothOn: radio?.enabled ?? false
    readonly property var gadget: Bluetooth.devices.values.find(d => d.connected) ?? null
    function flipBluetooth(): void { if (radio) radio.enabled = !radio.enabled }

    // ---- Battery and power
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery?.isPresent && battery?.isLaptopBattery || false
    readonly property int charge: Math.round((battery?.percentage ?? 0) * 100)
    readonly property bool held: battery?.state === UPowerDeviceState.PendingCharge // plugged in, but told to stop at 80%
    readonly property bool charging: held || battery?.state === UPowerDeviceState.Charging || battery?.state === UPowerDeviceState.FullyCharged
    readonly property bool plugged: charging || !UPower.onBattery // also when the charger is too weak to fill it
    // An app for this laptop may set modes that the power service does not know and keeps quiet about: the fastest one of
    // some laptops, and one of its own.
    FileView { id: firm; path: "/sys/firmware/acpi/platform_profile"; printErrors: false; watchChanges: true; onFileChanged: reload() }
    readonly property string unknown: /^(custom|max-power)$/.exec(firm.loaded ? firm.text().trim() : "")?.[0] ?? ""
    readonly property int mode: unknown === "custom" ? -1 : unknown ? PowerProfile.Performance : PowerProfiles.profile // -1: none of the three
    function setMode(to: int): void {
        onward.stop();
        if (to === mode) return;
        if (!unknown || PowerProfiles.profile !== to) { PowerProfiles.profile = to; return; }
        onward.to = to; // the service thinks it is there already, so it has to go by way of another one
        PowerProfiles.profile = to !== PowerProfile.Balanced ? PowerProfile.Balanced : PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : PowerProfile.PowerSaver;
        onward.start();
    }
    Timer { id: onward; property int to; interval: 250; onTriggered: PowerProfiles.profile = to }
    readonly property bool saving: mode === PowerProfile.PowerSaver
    readonly property bool filling: battery?.state === UPowerDeviceState.Charging
    readonly property int watts: filling ? Math.round(Math.abs(battery.changeRate)) : 0 // what goes into the battery. 0 where the computer does not tell
    property int limit: 0 // what the battery stops at, or 0 when it cannot be told to
    function askLimit(): void { stops.running = true }
    Process { id: stops; command: ["/usr/lib/glos/glos-charge"]; stdout: StdioCollector { onStreamFinished: machine.limit = Number(text) || 0 } }
    onHasBatteryChanged: if (hasBattery) askLimit()
    Component.onCompleted: if (hasBattery) askLimit()
    // How fast it empties or fills, evened out: one busy second would make hours come and go.
    property real pace: 0
    onFillingChanged: { pace = 0; if (filling) askLimit(); }
    Connections {
        target: machine.battery
        function onEnergyChanged() { machine.feel() }
        function onChangeRateChanged() { machine.feel() }
    }
    function feel(): void {
        const now = Math.abs(battery?.changeRate ?? 0);
        if (now > 0.2) pace = pace ? pace * 0.8 + now * 0.2 : now;
    }
    readonly property string left: {
        if (held) return "Charging paused";
        if (battery?.state === UPowerDeviceState.FullyCharged) return "Full";
        const stop = filling && limit > 0 && limit < 100 && charge < limit ? limit : 100;
        const rate = pace || Math.abs(battery?.changeRate ?? 0);
        const known = rate > 0.2 && battery.energy > 0 && battery.energyCapacity > 0;
        const s = known ? (filling ? battery.energyCapacity * stop / 100 - battery.energy : battery.energy) / rate * 3600 : filling ? battery.timeToFull * (stop - charge) / Math.max(1, 100 - charge) : battery?.timeToEmpty ?? 0;
        if (s <= 0 || s > 48 * 3600 || (!filling && charging)) return "";
        const all = Math.max(1, s < 3600 ? Math.round(s / 60) : Math.round(s / 300) * 5), h = Math.floor(all / 60), m = all % 60;
        const clock = [...(h ? [h + " h"] : []), ...(m ? [m + " min"] : [])].join(" ");
        return !filling ? clock + " left" : (stop < 100 ? stop + "% in " : "Full in ") + clock;
    }
    readonly property bool fast: mode === PowerProfile.Performance
    function flipSaving(): void { setMode(saving ? PowerProfile.Balanced : PowerProfile.PowerSaver) }
    // ---- Screen. A laptop has a real backlight; other screens are dimmed in the picture itself.
    property bool backlight: false
    property int lamp: 100
    readonly property int brightness: backlight ? lamp : Settings.all.brightness ?? 100
    readonly property bool warm: Settings.all.nightLight ?? false
    function setBrightness(value: real, quiet = false): void { // quiet: GlOS does it, so nothing is shown or heard
        const v = Math.round(Math.max(backlight ? 1 : 30, Math.min(100, value)));
        if (backlight) {
            lampOwn.restart();
            if (v !== lamp) { lamp = v; if (!quiet) dimmed(); }
            if (!lampPace.running) lampPace.start();
        } else {
            Settings.set("brightness", v);
        }
    }
    function stepBrightness(steps: int): void { setBrightness(Math.round(brightness / 5 + steps) * 5) } // for the keys
    signal dimmed() // somebody changed it. Reading it anew does not count: 55% can come back as 53%
    onBrightnessChanged: if (!backlight) dimmed()
    function readLamp(): void { lampRead.running = true }
    // Changed by another program, such as the Settings window.
    property string lampFile: ""
    property bool lampSeen: false
    FileView { path: machine.lampFile; watchChanges: true; printErrors: false; onFileChanged: if (!lampOwn.running) lampLook.restart() }
    Timer { id: lampLook; interval: 60; onTriggered: { machine.lampSeen = true; machine.readLamp(); } }
    Timer { id: lampOwn; interval: 500 } // what the file says now is our own doing
    Process {
        id: lampRead
        command: ["brightnessctl", "-m", "-c", "backlight"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const share = /^([^,]+),.*,(\d+)%,/.exec(text), seen = machine.lampSeen;
                machine.lampSeen = false;
                machine.backlight = share !== null;
                if (!share) return;
                machine.lampFile = `/sys/class/backlight/${share[1]}/brightness`;
                if (lampOwn.running || Number(share[2]) === machine.lamp) return;
                machine.lamp = Number(share[2]);
                if (seen) machine.dimmed();
            }
        }
    }
    Timer { id: lampPace; interval: 40; onTriggered: Quickshell.execDetached(["brightnessctl", "-q", "-c", "backlight", "set", machine.lamp + "%"]) }

    readonly property int soft: backlight ? 100 : brightness

    // ---- Windows side by side
    readonly property bool tiled: Settings.all.tile ?? false
    function tileWindows(on: bool): void { Settings.set("tile", on) }

    // ---- The person
    readonly property string face: Settings.all.face ? Settings.file(Settings.all.face) : Qt.resolvedUrl("icons/pic-you.png")
    readonly property string login: Quickshell.env("USER") ?? ""
    property string person: Quickshell.env("USER") ?? ""
    FileView { path: "/etc/passwd"; watchChanges: true; onFileChanged: machine.readName() }
    property bool virtual: false // a machine inside another one
    Process { running: true; command: ["systemd-detect-virt", "-q", "--vm"]; onExited: code => machine.virtual = code === 0 }
    function readName(): void { who.running = true }
    Process {
        id: who
        command: ["getent", "passwd", Quickshell.env("USER")]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const full = (text.split(":")[4] ?? "").split(",")[0];
                const name = full || machine.person;
                machine.person = name.charAt(0).toUpperCase() + name.slice(1);
            }
        }
    }
}
