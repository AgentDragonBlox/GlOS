import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// When the Wi-Fi gets weak, to one bar, and a network that was used before is much stronger, the computer moves there.
Scope {
    id: roam
    readonly property bool weak: (Settings.all.wifiRoam ?? true) && Machine.wifiOn && !Machine.cable && Machine.network !== null && Machine.signal < 2 && Machine.network.name !== Settings.all.wifiKept
    property var from: null
    property var to: null // while it moves
    property var rest: ({}) // name -> until when it is left alone
    property int looks: 0
    property var saved: ({}) // name -> { auto, paid }
    onWeakChanged: looks = 0

    // Less and less often, as looking takes a moment of the connection.
    Timer { running: roam.weak && !roam.to; repeat: true; interval: roam.looks === 0 ? 6000 : roam.looks < 4 ? 45000 : 180000; onTriggered: { roam.looks++; ask.running = true; look.restart(); } }
    Timer { id: look; interval: 7000; onTriggered: roam.pick() }
    Process {
        id: ask
        command: ["sh", "-c", 'nmcli device wifi rescan 2>/dev/null; nmcli -t -f UUID,TYPE connection show | sed -n "s/:802-11-wireless$//p" | while read -r id; do nmcli -e no -g connection.autoconnect,connection.metered,802-11-wireless.ssid connection show "$id" | paste -sd "\t" -; done']
        stdout: StdioCollector { onStreamFinished: { const all = {}; for (const l of text.split("\n")) { const [auto, paid, ...name] = l.split("\t"); if (name.length) all[name.join("\t")] = { auto: auto === "yes", paid: paid === "yes" }; } roam.saved = all; } }
    }
    function free(): void { if (Settings.all.wifiKept && Machine.network && Machine.network.name !== Settings.all.wifiKept) Settings.set("wifiKept", "") }
    // What the person took while it was strong may be left when it gets weak. How strong it is, is only known some seconds later.
    Timer { id: firm; interval: 20000; onTriggered: if (Machine.signal > 1 && Settings.all.wifiKept === Machine.network?.name) Settings.set("wifiKept", "") }
    function wait(name: string, minutes: int): void { rest = Object.assign({}, rest, { [name]: Date.now() + minutes * 60000 }) }
    function pick(): void {
        if (!weak || to) return;
        const mine = Machine.network.signalStrength, dear = Settings.all.paidWifi ?? [], name = Machine.network.name;
        const best = Machine.wifi.networks.values.filter(n => n.name && n.known && !n.connected && n.signalStrength > 0.5 && n.signalStrength - mine >= 0.25
            && saved[n.name]?.auto && (!(saved[n.name].paid || dear.includes(n.name)) || dear.includes(name)) && !(rest[n.name] > Date.now())).sort((a, b) => b.signalStrength - a.signalStrength)[0];
        if (!best) return;
        from = Machine.network; to = best;
        late.restart();
        best.connect();
    }
    function settle(well: bool): void {
        late.stop();
        const old = from, now = to;
        from = to = null;
        if (well) { if (old) wait(old.name, 1); return; }
        if (now) wait(now.name, 15);
        if (!Machine.network) old?.connect();
    }
    Timer { id: late; interval: 30000; onTriggered: roam.settle(roam.to?.connected ?? false) }
    Connections {
        target: roam.to
        function onConnectedChanged() { if (roam.to.connected) roam.settle(true) }
        function onConnectionFailed() { roam.settle(false) }
    }

    // A phone that shares its internet is paid by size. It tells so once connected, and is not moved to later.
    Connections { target: Machine; function onNetworkChanged() { if (Machine.network) { cost.restart(); firm.restart(); Qt.callLater(roam.free); } } }
    Timer { id: cost; running: true; interval: 6000; onTriggered: if (Machine.network) { paid.name = Machine.network.name; paid.running = true; } }
    Process {
        id: paid
        property string name: ""
        command: ["nmcli", "-g", "GENERAL.METERED", "device", "show", Machine.wifi?.name ?? "none"]
        stdout: StdioCollector {
            onStreamFinished: {
                const all = Settings.all.paidWifi ?? [], yes = text.startsWith("yes");
                if (text && yes !== all.includes(paid.name)) Settings.set("paidWifi", yes ? [...all, paid.name].slice(-20) : all.filter(n => n !== paid.name));
            }
        }
    }
}
