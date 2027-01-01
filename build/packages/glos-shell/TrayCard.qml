import GlOS
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower

// A right click on the right bar, on a drop or on the start logo: the thing itself in a small card, ready to use, with the way to its settings.
MenuWindow {
    id: menu

    readonly property string kind: Desk.card?.kind ?? ""
    readonly property int wide: 270
    readonly property real from: Desk.card?.from ?? 0 // the middle of what was pressed, from the right side of the screen

    name: "tray"
    anchors { right: true; bottom: true }
    margins.right: Math.round(Math.max(-15, Math.min(Desk.wide - wide - 54, from - wide / 2 - 39)) / 3) * 3
    margins.bottom: 51 + Desk.rise
    mask: overBar
    implicitWidth: wide + 78
    readonly property int most: Math.floor((Desk.high - 51 - Desk.rise + 27) / 3) * 3 // some apps offer more than fits on the screen: that scrolls
    implicitHeight: Math.min(most, Math.ceil((body.height + 78) / 3) * 3)
    firstFocus: rows

    Sheet { x: 39; y: 39; width: menu.wide; height: menu.implicitHeight - 78; radius: 20; drop: Qt.vector3d(12, 26, 0.34) }
    Flickable {
        id: view
        x: 39; y: 39
        width: menu.wide; height: menu.implicitHeight - 78
        contentHeight: body.height
        interactive: contentHeight > height
        clip: interactive
        boundsBehavior: Flickable.StopAtBounds
        // The keys take the picture along.
        function follow(): void { if (interactive && rows.aim >= 0) contentY = (contentHeight - height) * rows.aim / Math.max(1, rows.flat.length - 1) }
        Column {
            id: body
            width: menu.wide
            Loader {
                id: top
                active: menu.visible && menu.kind !== "app" && menu.kind !== "bar"
                visible: active
                x: 14; width: menu.wide - 28
                sourceComponent: ({ net: net, sound: sound, power: power, time: time, print: paper })[menu.kind] ?? null
            }
            MenuRows {
                id: rows
                bare: true
                wide: menu.wide
                groups: {
                    const go = page => () => Apps.settings(page);
                    switch (menu.kind) {
                    case "net": return [{ title: "", rows: [{ name: top.item?.said || "Check the connection", path: Icons.lens, long: true, go: () => top.item?.sign ? Qt.openUrlExternally(top.item.sign) : top.item?.check() }, { name: "Internet settings", path: Icons.wifi, go: go("Internet") }] }];
                    case "sound": return [...(Machine.speakers.length > 1 ? [{ title: "Play on", rows: Machine.speakers.map(s => ({ name: Machine.plain(s), path: /head|bluez|buds/i.test((s.name ?? "") + (s.description ?? "")) ? Icons.phones : Icons.speaker + Icons.loud, tick: s === Machine.speaker, go: () => Machine.playThrough(s) })) }] : []), { title: "", rows: [{ name: "Sound settings", path: Icons.vol, go: go("Sound") }] }];
                    case "power": return [{ title: "", rows: [{ name: "Stay awake", path: Icons.sun, tick: Desk.awake, go: () => Desk.awake = !Desk.awake }, { name: Machine.hasBattery ? "Battery settings" : "Power settings", path: Machine.hasBattery ? Icons.bat : Icons.plug, go: go("Battery") }] }];
                    case "time": return [{ title: "", rows: [{ name: "Do not disturb", path: Icons.moon, tick: Settings.all.quiet ?? false, go: () => Settings.set("quiet", !(Settings.all.quiet ?? false)) }, { name: "Open Calendar", path: Icons.dates, go: () => Apps.open(Apps.named("Calendar")) }, { name: "Notification settings", path: Icons.bell, go: go("Notifications") }] }];
                    case "bar": return [{ title: "Taskbar", rows: [
                        { name: "Hides itself", path: Icons.down, tick: Settings.all.barHides ?? false, go: () => Settings.set("barHides", !(Settings.all.barHides ?? false)) },
                        { name: "Small window pictures", path: Icons.picture, tick: Settings.all.peek ?? true, go: () => Settings.set("peek", !(Settings.all.peek ?? true)) },
                        { name: "Apps in the background", path: Icons.drop, tick: Settings.all.trayDrop ?? true, go: () => Settings.set("trayDrop", !(Settings.all.trayDrop ?? true)) }] },
                        { title: "", rows: [{ name: "Taskbar settings", path: Icons.pen, go: go("Desktop/Taskbar") }] }];
                    case "print": return [{ title: "", rows: [...Printing.jobs.slice(0, 1).map(j => Printing.fix(j)).filter(f => f).map(f => ({ name: f.text, path: Icons.tick, go: () => { Desk.close(); f.invoke(); } })), ...Printing.jobs.slice(0, 4).map(j => ({ name: Printing.jobs.length > 1 ? "Stop \u201c" + j.title + "\u201d" : "Stop printing", path: Icons.cross, go: () => { const last = Printing.jobs.length < 2; Printing.stop(j.id); if (last) Desk.close(); } })), { name: "Printer settings", path: Icons.printer, go: go("Devices") }] }];
                    case "app": return own.groups;
                    }
                    return [];
                }
                onGroupsChanged: view.contentY = 0
                onAimChanged: view.follow()
            }
        }
    }
    ScrollMark { parent: view; view: view; z: 1; color: Qt.rgba(1, 1, 1, 0.45) }

    // ---- What an app of the drop offers itself, one level at a time.
    QtObject {
        id: own
        readonly property var app: menu.kind === "app" ? Desk.card.app : null
        property var deeper: [] // the entries that were opened to get here
        readonly property var level: deeper.length ? levels.objectAt(deeper.length - 1) : list
        onAppChanged: deeper = []
        readonly property var groups: {
            if (!app) return [];
            const back = deeper.length ? [{ name: deeper[deeper.length - 1].text, path: Icons.back, go: () => own.deeper = own.deeper.slice(0, -1) }] : [];
            const all = [{ title: back.length ? "" : Desk.nameOf(app), rows: back }];
            for (const e of level?.children?.values ?? []) {
                if (e.isSeparator) { if (all[all.length - 1].rows.length) all.push({ title: "", rows: [] }); continue; }
                if (!e.text) continue;
                all[all.length - 1].rows.push({ name: e.text, icon: e.icon, off: !e.enabled, tick: e.checkState === Qt.Checked, more: e.hasChildren, go: () => { if (e.hasChildren) { own.deeper = [...own.deeper, e]; return; } Desk.close(); e.triggered(); } });
            }
            if (!app.hasMenu) all[0].rows.push({ name: "Open", path: Icons.ahead, go: () => { const a = app; Desk.close(); Desk.opening(a.id ?? ""); a.activate(); } });
            return all.filter(g => g.rows.length);
        }
    }
    // An entry only lives while its own list is open, so every level on the way stays open.
    QsMenuOpener { id: list; menu: own.app?.menu ?? null }
    Instantiator { id: levels; model: ScriptModel { values: own.deeper } delegate: QsMenuOpener { required property var modelData; menu: modelData } }
    onVisibleChanged: if (!visible) own.deeper = []

    // ---- Internet: how fast it is right now, and what is wrong when it does not work.
    Component {
        id: net
        Column {
            id: line
            topPadding: 14; spacing: 10
            property var down: []
            property var up: []
            property string said: ""
            property string sign: "" // where a network wants people to sign in
            function speed(n: real): string { return n >= 1e6 ? (n / 1e6).toFixed(n < 1e7 ? 1 : 0) + " MB/s" : Math.round(n / 1e3) + " KB/s" }
            function check(): void { said = "Checking\u2026"; test.running = true }
            Tile {
                width: parent.width
                name: Machine.wifi ? "Wi-Fi" : "Internet"
                kind: Machine.wifi && !Machine.cable ? "net" : "cable"; level: Machine.network ? Machine.bars(Machine.network) : 4
                on: Machine.wifi ? Machine.wifiOn : Machine.online
                now: Machine.network ? Machine.network.name : Machine.cable ? "By cable" : Machine.wifi && !Machine.wifiOn ? "Off" : "Not connected"
                onFlipped: if (Machine.wifi) Machine.flipWifi()
            }
            Item {
                width: parent.width; height: 66
                Words { height: 16; size: 12.5; weight: Font.DemiBold; text: line.speed(line.down[line.down.length - 1] ?? 0) + " down" }
                Words { anchors.right: parent.right; height: 16; size: 12.5; weight: Font.Normal; text: line.speed(line.up[line.up.length - 1] ?? 0) + " up" }
                Slab {
                    y: 22; width: parent.width; height: 44; radius: 12
                    high: Look.black ? Qt.rgba(1, 1, 1, 0.08) : Look.blue ? Qt.rgba(0, 28 / 255, 74 / 255, 0.28) : Qt.rgba(0, 14 / 255, 32 / 255, 0.28)
                    dent: Qt.vector3d(1, 3, 0.4)
                }
                // The last half minute, as water in a trough.
                Shape {
                    id: water
                    x: 4; y: 26; width: parent.width - 8; height: 36
                    preferredRendererType: Shape.CurveRenderer
                    readonly property real most: Math.max(20000, ...line.down, ...line.up)
                    function wave(all: var, close: bool): string {
                        const n = 30, at = i => (height - 2 - (height - 6) * Math.sqrt((all[all.length - 1 - (n - i)] ?? 0) / most)).toFixed(1), step = width / n;
                        let d = "M0 " + at(0);
                        for (let i = 1; i <= n; i++) d += ` C${((i - 0.5) * step).toFixed(1)} ${at(i - 1)} ${((i - 0.5) * step).toFixed(1)} ${at(i)} ${(i * step).toFixed(1)} ${at(i)}`;
                        return close ? d + `V${height - 8}a8 8 0 0 1 -8 8H8a8 8 0 0 1 -8 -8Z` : d;
                    }
                    ShapePath { strokeWidth: -1; fillGradient: LinearGradient { y1: 0; y2: 36; GradientStop { position: 0; color: "#c08fe4ff" } GradientStop { position: 1; color: "#802f9fee" } } PathSvg { path: water.wave(line.down, true) } }
                    ShapePath { strokeWidth: 1.5; strokeColor: "#d0ffffff"; fillColor: "transparent"; PathSvg { path: water.wave(line.up, false) } }
                }
            }
            Item { width: 1; height: 1 }
            Process {
                id: gauge
                running: true
                command: ["bash", "-c", 'while :; do i=$(ip -o route show default 2>/dev/null | sed -n "1s/.* dev \\([^ ]*\\).*/\\1/p"); if [[ $i ]]; then echo "$i $(</sys/class/net/$i/statistics/rx_bytes) $(</sys/class/net/$i/statistics/tx_bytes) ${EPOCHREALTIME/[.,]/}"; else echo none; fi; sleep 1; done']
                property var last: null
                stdout: SplitParser {
                    onRead: said => {
                        const [name, down, up, at] = said.split(" "), was = gauge.last, now = { name: name, down: Number(down), up: Number(up), at: Number(at) / 1e6 };
                        gauge.last = now;
                        const fair = was && was.name === name && name !== "none" && now.at > was.at;
                        if (was) { line.down = [...line.down, fair ? Math.max(0, now.down - was.down) / (now.at - was.at) : 0].slice(-31); line.up = [...line.up, fair ? Math.max(0, now.up - was.up) / (now.at - was.at) : 0].slice(-31); }
                    }
                }
            }
            Process {
                id: test
                command: ["bash", "-c", 'r=$(ip -o route show default 2>/dev/null | sed -n "1s/.* via \\([^ ]*\\).*/\\1/p"); a=$(timeout 12 nmcli networking connectivity check 2>/dev/null); n=no; [[ -z $r ]] || ! ping -c 1 -W 2 "$r" >/dev/null 2>&1 || n=yes; echo "${r:-none} ${a:-none} $n"']
                stdout: StdioCollector {
                    onStreamFinished: {
                        const [router, state, near] = text.trim().split(" ");
                        line.sign = state === "portal" ? "http://ping.archlinux.org/nm-check.txt" : "";
                        line.said = state === "full" ? "Everything works" : state === "portal" ? "Sign in to this network" : router === "none" ? "Not connected to a network" : near === "yes" ? "Your router works, the internet behind it does not" : "Your router does not answer. Try turning it off and on";
                    }
                }
            }
        }
    }

    // ---- Sound: all of it, and every app that plays.
    Component {
        id: sound
        Column {
            id: mix
            topPadding: 14; spacing: 12
            readonly property var playing: Pipewire.nodes.values.filter(n => n.isStream && n.audio && n.type === PwNodeType.AudioOutStream && n.name !== "glos-sound").slice(0, 4)
            PwObjectTracker { objects: mix.playing }
            Tile {
                width: parent.width
                name: "Sound"; kind: "sound"; level: Machine.silent ? 0 : Machine.volume
                on: Machine.speaker !== null && !Machine.muted
                now: !Machine.speaker ? "No speakers" : Machine.muted ? "Off" : Machine.plain(Machine.speaker)
                onFlipped: Machine.mute()
            }
            Level { width: parent.width; name: "Volume"; value: Math.min(100, Machine.volume); faded: Machine.muted; now: Machine.muted ? "Off" : Machine.volume + "%"; onMoved: value => Machine.setVolume(value) }
            Repeater {
                model: ScriptModel { values: mix.playing }
                Level {
                    required property var modelData
                    readonly property int much: Math.round((modelData.audio?.volume ?? 0) * 100)
                    width: mix.width
                    name: modelData.properties["application.name"] || Machine.nameOf(modelData)
                    value: Math.min(100, much); faded: modelData.audio?.muted ?? false; now: much + "%"
                    onMoved: value => { if (modelData.audio) { modelData.audio.muted = false; modelData.audio.volume = value / 100; } }
                }
            }
            Item { width: 1; height: 1 }
        }
    }

    // ---- Battery, or only the power on a computer without one.
    Component {
        id: power
        Column {
            topPadding: 14; spacing: 12
            Component.onCompleted: if (Machine.hasBattery) Machine.askLimit()
            Item {
                visible: Machine.hasBattery
                width: parent.width; height: 36
                Words { id: most; height: 36; size: 27; weight: Font.DemiBold; text: Machine.charge + "%" }
                Words { visible: Machine.watts > 0; x: most.width + 10; y: 5; height: 32; size: 13; weight: Font.Normal; text: Machine.watts + " W" } // what goes in
                Words { anchors.right: parent.right; y: 5; height: 32; size: 13; weight: Font.Normal; text: Machine.left || (Machine.plugged ? "Plugged in" : "") }
            }
            Slab {
                visible: Machine.hasBattery
                width: parent.width; height: 14; radius: 7
                high: Qt.rgba(0, 14 / 255, 32 / 255, 0.34); dent: Qt.vector3d(1, 3, 0.45); lip: 0.2
                Rectangle {
                    x: 2; y: 2; height: 10; radius: 5; width: Math.max(10, (parent.width - 4) * Machine.charge / 100)
                    readonly property bool low: Machine.charge <= 15 && !Machine.charging
                    gradient: Gradient { GradientStop { position: 0; color: parent?.low ? "#ffb59c" : "#c4f59c" } GradientStop { position: 1; color: parent?.low ? "#dc4d2c" : "#45b53c" } }
                }
            }
            Row {
                id: ways
                width: parent.width
                spacing: 6
                readonly property var all: [{ value: PowerProfile.PowerSaver, name: "Saver" }, { value: PowerProfile.Balanced, name: "Balanced" }, ...(PowerProfiles.hasPerformanceProfile ? [{ value: PowerProfile.Performance, name: "Fast" }] : [])]
                Repeater {
                    model: ways.all
                    Press {
                        id: way
                        required property var modelData
                        readonly property bool on: PowerProfiles.profile === modelData.value
                        width: (ways.width - ways.spacing * (ways.all.length - 1)) / ways.all.length; height: 34
                        name: modelData.name
                        Accessible.checked: on
                        onUsed: PowerProfiles.profile = modelData.value
                        Slab {
                            anchors.fill: parent; radius: 12
                            glossy: way.on && !Look.black
                            high: way.on ? (Look.black ? Qt.rgba(1, 1, 1, 0.24) : "#6fd6ff") : Qt.rgba(1, 1, 1, way.lit ? 0.2 : 0.1)
                            upper: way.on && !Look.black ? "#1d8fe6" : high; lower: way.on && !Look.black ? "#0e74cb" : high; base: way.on && !Look.black ? "#3fb4f2" : high
                            lit: Qt.vector3d(1, 0.7, way.on ? 0.8 : 0.4); ring: Qt.vector2d(0.8, 0.16)
                        }
                        Words { anchors.fill: parent; align: Text.AlignHCenter; size: 13; weight: way.on ? Font.DemiBold : Font.Medium; text: way.modelData.name }
                    }
                }
            }
            Item { width: 1; height: 1 }
        }
    }

    // ---- What is being printed.
    Component {
        id: paper
        Column {
            id: papers
            topPadding: 14; spacing: 10
            Repeater {
                model: Printing.jobs.slice(0, 4)
                Column {
                    id: job
                    required property var modelData
                    readonly property bool bad: modelData.stopped || modelData.broken
                    width: papers.width; spacing: 5
                    Words { width: parent.width; height: 18; size: 14; weight: Font.DemiBold; elide: Text.ElideRight; text: job.modelData.title }
                    Item {
                        width: parent.width; height: 16
                        Words { id: how; height: 16; size: 12.5; weight: Font.Normal; color: job.bad ? "#ffd27a" : "white"; text: Printing.word(job.modelData) }
                        Words { anchors.right: parent.right; width: Math.max(0, parent.width - how.implicitWidth - 14); visible: width > 60; align: Text.AlignRight; height: 16; size: 12.5; weight: Font.Normal; elide: Text.ElideRight; text: Printing.plain(job.modelData.printer) }
                    }
                    Slab {
                        visible: job.modelData.pages > 0
                        width: parent.width; height: 10; radius: 5
                        high: Qt.rgba(0, 14 / 255, 32 / 255, 0.34); dent: Qt.vector3d(1, 3, 0.45); lip: 0.2
                        Rectangle { x: 2; y: 2; height: 6; radius: 3; width: Math.max(6, (parent.width - 4) * Math.min(1, (job.modelData.page ?? 0) / Math.max(1, job.modelData.pages))); color: job.bad ? "#ffd27a" : "#8fe4ff"; Behavior on width { NumberAnimation { duration: 400 } } }
                    }
                }
            }
            Item { width: 1; height: 1 }
            readonly property bool none: !Printing.on
            onNoneChanged: if (none) Desk.close()
        }
    }

    // ---- The day, and what is still to come.
    Component {
        id: time
        Column {
            id: day
            topPadding: 12; spacing: 6
            property var soon: []
            SystemClock { id: clock; enabled: When.ticking; precision: SystemClock.Minutes }
            Process { running: true; command: ["glos", "-soon"]; stdout: StdioCollector { onStreamFinished: { try { day.soon = JSON.parse(text).filter(e => e.all || e.start > Date.now() / 1000).slice(0, 3); } catch (e) {} } } }
            Words { width: parent.width; height: 26; size: 19; weight: Font.DemiBold; text: Qt.formatDate(clock.date, "dddd") }
            Words { width: parent.width; height: 20; size: 14; weight: Font.Normal; text: Qt.formatDate(clock.date, "d MMMM yyyy") }
            Repeater {
                model: day.soon
                Item {
                    required property var modelData
                    width: day.width; height: 26
                    Rectangle { y: 6; width: 4; height: 14; radius: 2; color: "#8fe4ff" }
                    Words { x: 14; width: parent.width - 14 - hour.width - 8; height: 26; size: 13.5; text: parent.modelData.name; elide: Text.ElideRight }
                    Words { id: hour; anchors.right: parent.right; height: 26; size: 12.5; weight: Font.Normal; readonly property bool later: parent.modelData.day !== Qt.formatDate(clock.date, "yyyy-MM-dd"); text: later ? "Tomorrow" + (parent.modelData.all ? "" : " " + When.said(parent.modelData.hour)) : parent.modelData.all ? "All day" : When.said(parent.modelData.hour) }
                }
            }
            Item { width: 1; height: 2 }
        }
    }
}
