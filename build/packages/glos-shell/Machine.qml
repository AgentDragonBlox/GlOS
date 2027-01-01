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
    readonly property bool saving: PowerProfiles.profile === PowerProfile.PowerSaver
    readonly property string left: {
        if (held) return "Charging paused";
        const s = charging ? battery.timeToFull : battery?.timeToEmpty ?? 0;
        if (!s) return "";
        const h = Math.floor(s / 3600), m = Math.round(s % 3600 / 60);
        return (h ? h + " h " : "") + m + " min " + (charging ? "to full" : "left");
    }
    function flipSaving(): void { PowerProfiles.profile = saving ? PowerProfile.Balanced : PowerProfile.PowerSaver }
    // ---- Screen. A laptop has a real backlight; other screens are dimmed in the picture itself.
    property bool backlight: false
    property int lamp: 100
    readonly property int brightness: backlight ? lamp : Settings.all.brightness ?? 100
    readonly property bool warm: Settings.all.nightLight ?? false
    function setBrightness(value: real): void {
        const v = Math.round(Math.max(backlight ? 1 : 30, Math.min(100, value)));
        if (backlight) {
            lampOwn.restart();
            if (v !== lamp) { lamp = v; dimmed(); }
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
