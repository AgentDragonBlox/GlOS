import GlOS
import QtQuick
import QtQuick.Shapes

// System monitor: five parts of the computer as levels, one of them as a live picture, and which apps use it.
AppWindow {
    id: win

    title: "System monitor"
    width: 801; height: 531
    minimumWidth: 450; minimumHeight: 300
    visible: true
    readonly property bool thin: width < 600
    readonly property bool low: height < 420
    readonly property bool bar: (Settings.all.monitorBar ?? true) && state !== null // only while there is something to tell or to do
    readonly property bool back: Settings.all.monitorBack ?? true // background apps too
    paneLeft: thin ? 56 : 190
    paneBottom: bar ? (low ? 46 : 58) : 10
    readonly property color dim2: win.ink.r > 0.5 ? "#bcc8d2" : "#3f5b75"

    // ---- What there is to tell
    readonly property var parts: ({ cpu: ["Processor", "#1b9a5f", "#4ad494"], mem: ["Memory", "#1c78d0", "#55b4f9"], gpu: ["Graphics", "#7a4fd8", "#ab8cf7"], disk: ["Disk", "#c9760a", "#f8b840"], net: ["Internet", "#cf3f74", "#f880ab"] })
    readonly property string part: Load.part
    readonly property var now: Load.now
    readonly property var cards: part === "gpu" && (now.cards ?? []).length > 1 ? now.cards : [] // two or more: each gets a graph of its own
    readonly property var inside: low ? [] : (now.about?.[part] ?? []).filter(f => !cards.some(c => c.where === f.where)).slice(0, 4) // what this part is, one line for each
    function fact(card: var): var { return (now.about?.gpu ?? []).find(f => f.where === card.where) ?? { name: "", tell: "" } }
    function short(where: string): string { // "NVIDIA", or "Card 2" when they come from one maker
        const at = cards.findIndex(c => c.where === where), names = { "0x10de": "NVIDIA", "0x8086": "Intel", "0x1002": "AMD" }, maker = cards[at]?.maker;
        return at < 0 ? "" : names[maker] && cards.filter(c => c.maker === maker).length === 1 ? names[maker] : "Card " + (at + 1);
    }
    function full(card: var): string { const n = short(card.where), name = fact(card).name; return n.startsWith("Card ") ? n + ": " + name : name }
    readonly property bool known: now.memAll !== undefined
    readonly property int gb: 1073741824
    function speed(v: real): string { return v >= 950e3 ? (v / 1e6).toFixed(1) + " MB/s" : v >= 500 ? Math.round(v / 1e3) + " KB/s" : "0" }
    function memory(v: real): string { return v >= 1000 * 1048576 ? (v / gb).toFixed(1) + " GB" : Math.round(v / 1048576) + " MB" }
    function room(v: real): string { return v >= 1e12 ? (v / 1e12).toFixed(1) + " TB" : Math.round(v / 1e9) + " GB" }
    function top(k: string): real { return k === "cpu" || k === "gpu" ? 100 : k === "mem" ? now.memAll ?? 1 : Math.max(k === "disk" ? 1e7 : 1e6, Load.most(k) * 1.15) }
    function level(k: string): real { return !known ? 0 : k === "disk" ? 1 - now.free / Math.max(1, now.size) : Math.max(0, Math.min(1, now[k] / top(k))) }
    function tell(k: string): string {
        if (!known) return " ";
        return k === "mem" ? memory(now.mem) : k === "disk" ? room(now.free) + " free" : k === "net" ? speed(now.net) : now[k] < 0 ? "Not known" : Math.round(now[k]) + "%";
    }
    // Only what a number alone does not tell: how much is free of how much.
    function mood(k: string): string {
        if (!known) return "";
        return k === "mem" ? memory(now.memAll - now.mem).replace(" GB", "") + " of " + Math.ceil(now.memAll / gb) + " GB is free" : k === "disk" ? room(now.free) + " of " + room(now.size) + " is free" : "";
    }
    function cell(row: var, k: string): string { return k === "card" ? short(row.card ?? "") : k === "mem" ? memory(row.mem) : k === "disk" || k === "net" ? speed(row[k]) : now.gpu < 0 && k === "gpu" ? "" : Math.round(row[k]) + "%" }
    function picture(row: var): string { return row.id === "glos" ? "file:///usr/share/glos/shell/icons/pic-mark.png" : "image://app/" + (row.icon || "none") }

    // ---- The apps, the heaviest first, by the numbers that are shown. They hold still for a moment while the person moves over them or scrolls.
    property var rows: ({})
    property string pick
    property real peak: 1
    readonly property var columns: [...(thin ? [] : ["cpu", "mem"]), ...(cards.length ? ["card"] : []), ...(!thin && (part === "cpu" || part === "mem") ? [] : [part])]
    ListModel { id: lines }
    property var evened: ({}) // what each app used lately, or the order would change with every breath
    function even(row: var): var {
        const old = evened[row.id], own = Object.assign({}, row);
        if (old) for (const k of ["cpu", "gpu", "disk", "net"]) if (row[k] >= 0 && old[k] >= 0) own[k] = old[k] * 0.55 + row[k] * 0.45;
        return own;
    }
    function arrange(sort: bool, fresh = false): void {
        const find = search.text.trim().toLowerCase(), map = {};
        for (const row of Load.rows) map[row.id] = fresh ? even(row) : evened[row.id] ?? row;
        evened = rows = map;
        const all = Object.values(map);
        peak = Math.max(part === "mem" ? 1e8 : part === "cpu" || part === "gpu" ? 2 : 2e4, ...all.map(r => r[part] || 0));
        const fits = all.filter(r => (back || r.windows || r.id === "glos") && (!find || (r.name + " " + r.does).toLowerCase().includes(find)));
        const mb = r => Math.round(r.mem / 1048576), by = r => part === "mem" ? mb(r) : Math.round((r[part] || 0) / (part === "cpu" || part === "gpu" ? 1 : 1000));
        const ids = new Set(fits.map(r => r.id)), was = [];
        for (let i = 0; i < lines.count; i++) was.push(lines.get(i).key);
        const next = sort ? fits.sort((a, b) => by(b) - by(a) || mb(b) - mb(a) || a.name.localeCompare(b.name)).map(r => r.id) : [...was.filter(id => ids.has(id)), ...fits.filter(r => !was.includes(r.id)).map(r => r.id)];
        // Each row is moved to its place, so that it glides there and the list stays where it was scrolled to.
        for (let i = was.length - 1; i >= 0; i--) if (!ids.has(was[i])) { lines.remove(i); was.splice(i, 1); }
        next.forEach((id, i) => {
            const at = was.indexOf(id, i);
            if (at < 0) { lines.insert(i, { key: id }); was.splice(i, 0, id); }
            else if (at !== i) { lines.move(at, i, 1); was.splice(i, 0, was.splice(at, 1)[0]); }
        });
    }
    onPartChanged: { evened = {}; arrange(true); list.positionViewAtBeginning(); }
    onBackChanged: arrange(true)
    Timer { id: still; interval: 1800 }
    Connections {
        target: Load
        function onFresh() {
            win.arrange(!still.running && !list.moving, true);
            win.check();
        }
    }

    // ---- Closing an app
    property var closing: null // { id, name, mem, file, row }
    property var closed: null
    property bool stuck: false
    readonly property var picked: rows[pick] ?? null
    function shut(row: var): void {
        if (!row || row.id === "glos") return;
        if (row.id === "glos-monitor") return win.close();
        closed = null; stuck = false;
        if (!Load.shut(row.id, false)) return;
        closing = row;
        patience.restart();
        pick = "";
    }
    function check(): void {
        if (!closing || rows[closing.id]) return;
        closed = closing;
        closing = null; stuck = false;
        patience.stop();
        forget.restart();
    }
    function force(row: var): void { ask.show("Close \u201c" + row.name + "\u201d without asking it?", "Work in it that is not saved is lost.", [{ name: "Close anyway", go: () => Load.shut(row.id, true) }, { name: "Wait", blue: true }]) }
    Timer { id: patience; interval: 4000; onTriggered: win.stuck = win.closing !== null }
    Timer { id: forget; interval: 12000; onTriggered: win.closed = null }

    // How it is going, in a few words. Something has to last a while before it counts.
    property string busyId
    property int busyFor: 0
    onRowsChanged: {
        const most = Object.values(rows).filter(r => r.id !== "glos").sort((a, b) => b.cpu - a.cpu)[0];
        if (most && most.cpu > 50) { busyFor = busyId === most.id ? busyFor + 1 : 1; busyId = most.id; } else busyFor = 0;
    }
    readonly property var state: {
        if (closing) return stuck ? [picture(closing), closing.name + " is still open", "It may be asking you something."] : [picture(closing), "Closing " + closing.name, "One moment."];
        if (closed) return [picture(closed), "Closed " + closed.name, "That gives back " + memory(closed.mem) + " of memory."];
        if (picked) return [picture(picked), picked.name, picked.does || (picked.windows ? "A running app" : "Running in the background")];
        if (Load.paused) return ["pause", "Paused", "The numbers stand still until you carry on."];
        const most = Object.values(rows).filter(r => r.id !== "glos").sort((a, b) => b.mem - a.mem)[0];
        if (known && now.free < now.size * 0.05) return ["care", "The disk is almost full", "Only " + room(now.free) + " is left. Emptying the trash may help."];
        if (known && now.mem > now.memAll * 0.9) return ["care", "Memory is almost full", most ? "Closing " + most.name + " gives back " + memory(most.mem) + "." : "Closing an app helps."];
        if (known && now.heat >= 90) return ["care", "It is running hot", "Check that air can get in and out."];
        if (busyFor > 9 && rows[busyId]) return ["care", rows[busyId].name + " is working hard", "It uses " + Math.round(rows[busyId].cpu) + "% of the processor."];
        return null;
    }

    // ---- Around the middle
    frame: [
        BackButton { x: 12; y: 9; size: 16; thick: Load.paused ? 2.4 : 4.4; name: Load.paused ? "Carry on" : "Pause"; path: Load.paused ? Icons.play : Icons.pause; onUsed: Load.paused = !Load.paused },
        GlassText { visible: !win.thin; x: 57; y: 9; width: 128; height: 34; size: 14; weight: Font.DemiBold; text: "System monitor" },
        Field { id: search; x: win.thin ? 56 : 190; y: 11; width: Math.min(240, win.width - x - 160); hint: "Find an app"; onTextChanged: win.arrange(true); onEscaped: text = "" },
        GlassKey {
            x: win.width - 150; y: 11; name: "More"; size: 18; thick: 3.4; path: Icons.more
            onUsed: menu.show([{ name: Load.paused ? "Carry on" : "Pause", go: () => Load.paused = !Load.paused }, { name: "Background apps", tick: win.back, go: () => Settings.set("monitorBack", !win.back) }, { name: "Details bar", tick: Settings.all.monitorBar ?? true, go: () => Settings.set("monitorBar", !(Settings.all.monitorBar ?? true)) }], win.width - 266, 47)
        },
        Column {
            x: 10; y: 52
            width: win.thin ? 36 : 170
            spacing: 2
            Repeater {
                model: ["cpu", "mem", "gpu", "disk", "net"]
                Press {
                    id: way
                    required property string modelData
                    readonly property bool chosen: win.part === modelData
                    width: parent.width; height: 46
                    name: win.parts[modelData][0]
                    Accessible.name: name + ", " + win.tell(modelData)
                    onUsed: Load.part = modelData
                    Slab { anchors.fill: parent; radius: 12; visible: way.chosen; high: Tone.plate; lit: Qt.vector3d(1, 0, 0.5); drop: Qt.vector3d(1, 4, 0.14) }
                    Rectangle { anchors.fill: parent; radius: 12; visible: way.lit && !way.chosen; color: Qt.rgba(1, 1, 1, Look.dim ? 0.14 : 0.36) }
                    Slab { // a glass ball with a level in it
                        x: win.thin ? 3 : 8; anchors.verticalCenter: parent.verticalCenter
                        width: 30; height: 30; radius: 15
                        high: Look.dim ? Qt.rgba(0, 0, 0, 0.34) : Qt.rgba(1, 1, 1, 0.62)
                        dent: Qt.vector3d(1, 3, Look.dim ? 0.5 : 0.32); ring: Qt.vector2d(1, Look.dim ? 0.28 : 0.75); drop: Qt.vector3d(1, 3, 0.22)
                        Shape {
                            id: ball
                            property real level: win.level(way.modelData) * 26
                            Behavior on level { NumberAnimation { duration: 800; easing.type: Easing.InOutQuad } }
                            readonly property real half: Math.sqrt(Math.max(0, 169 - (13 - level) * (13 - level)))
                            x: 2; y: 2; width: 26; height: 26
                            visible: level > 0.4
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: "transparent"
                                fillGradient: LinearGradient { y1: 26 - ball.level; y2: 26; GradientStop { position: 0; color: win.parts[way.modelData][2] } GradientStop { position: 1; color: win.parts[way.modelData][1] } }
                                startX: 13 - ball.half; startY: 26 - ball.level
                                PathArc { x: 13 + ball.half; y: 26 - ball.level; radiusX: 13; radiusY: 13; useLargeArc: ball.level > 13; direction: PathArc.Counterclockwise }
                            }
                        }
                        Rectangle { x: 5; y: 2; width: 20; height: 12; radius: 7; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, Look.dim ? 0.5 : 0.8) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.05) } } }
                    }
                    GlassText { visible: !win.thin; x: 49; y: 7; width: 118; height: 16; weight: Font.DemiBold; text: way.name }
                    GlassText { visible: !win.thin; x: 49; y: 23; width: 118; height: 16; size: 12; text: win.tell(way.modelData) }
                }
            }
            GlassText { visible: health.visible; x: 9; width: 150; height: 34; weight: Font.DemiBold; text: "Health" }
            Column {
                id: health
                readonly property var facts: [win.now.heat >= 0 ? [Icons.heat, "Temperature", win.now.heat + "\u00b0, " + (win.now.heat < 65 ? "cool" : win.now.heat < 85 ? "warm" : "hot")] : null, win.now.charge >= 0 ? [Icons.battery, "Battery", win.now.charge + "%" + (win.now.minutes > 0 ? ", " + (win.now.minutes < 60 ? win.now.minutes + " minutes" : Math.round(win.now.minutes / 60) === 1 ? "1 hour" : Math.round(win.now.minutes / 60) + " hours") + (win.now.charging ? " to full" : " left") : win.now.charging ? ", plugged in" : "")] : null].filter(f => f)
                visible: !win.thin && win.height >= 480 && facts.length > 0
                Repeater {
                    model: health.facts
                    Item {
                        required property var modelData
                        width: 170; height: 42
                        Glyph { x: 14; anchors.verticalCenter: parent.verticalCenter; size: 19; thick: 1.8; color: Tone.glassInk; path: parent.modelData[0] }
                        GlassText { x: 49; y: 5; width: 118; height: 16; text: parent.modelData[1] }
                        GlassText { x: 49; y: 21; width: 118; height: 16; size: 12; text: parent.modelData[2] }
                    }
                }
            }
        },
        Item {
            visible: win.bar
            x: win.paneLeft + 4; y: win.height - win.paneBottom
            width: win.width - x - 10; height: win.paneBottom
            Image { id: art; visible: (win.state?.[0].includes(":") ?? false); anchors.verticalCenter: parent.verticalCenter; width: win.low ? 32 : 42; height: width; fillMode: Image.PreserveAspectFit; mipmap: true; sourceSize: Qt.size(128, 128); source: visible ? win.state[0] : "" }
            Slab {
                visible: !art.visible
                anchors.verticalCenter: parent.verticalCenter
                x: 3; width: win.low ? 27 : 36; height: width
                glossy: true
                high: "#ffe3a8"; upper: "#eaa637"; lower: "#d98a10"; base: "#ffd078"
                lit: Qt.vector3d(1, 1, 0.8); ring: Qt.vector2d(0.8, 0.3); drop: Qt.vector3d(1, 4, 0.28)
                Glyph { anchors.centerIn: parent; size: parent.width * 0.6; thick: 3.4; color: "white"; path: win.state?.[0] === "pause" ? Icons.pause : "M12 5v9M12 19h.01" }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: art.width + 10; width: (keys.width ? keys.x - 10 : parent.width) - x
                GlassText { width: parent.width; height: 17; size: 14; weight: Font.DemiBold; text: win.state?.[1] ?? "" }
                GlassText { width: parent.width; height: 17; text: win.state?.[2] ?? "" }
            }
            Row {
                id: keys
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 10
                GlassButton { visible: win.stuck || (!win.closing && !win.closed && (win.picked?.windows ?? false) && win.pick !== "glos-monitor"); name: "Show"; onUsed: Load.show((win.closing ?? win.picked).id) }
                GlassButton { visible: win.stuck; name: "Close anyway"; onUsed: win.force(win.closing) }
                GlassButton { visible: !win.closing && !win.closed && win.picked !== null && win.pick !== "glos"; name: "Close app"; onUsed: win.shut(win.picked) }
                GlassButton { visible: Load.paused && !win.picked && !win.closed && !win.closing; blue: true; name: "Carry on"; onUsed: Load.paused = false }
                GlassButton { visible: !!win.closed?.file; blue: true; name: "Open again"; onUsed: { Computer.start(["gio", "launch", win.closed.file]); win.closed = null } }
            }
        }
    ]

    // ---- The middle
    component Words: Text { color: win.ink; textFormat: Text.PlainText; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter; property real size: 13; font { family: "Inter Variable"; pixelSize: size; weight: Font.Medium; features: ({ tnum: 1 }) } }
    component Graph: Slab { // the last minute
        id: graph
        required property string key
        property bool tells: true
        property string path
        property real roof: 1
        readonly property color deep: win.parts[win.part][1]
        readonly property color pale: win.parts[win.part][2]
        function draw(): void { roof = win.top(win.part); path = Load.wave(key, width, height, roof) }
        height: win.low ? 44 : win.height > 640 ? Math.round(Math.max(190, win.height * 0.28)) : 108
        radius: 11
        high: win.dim ? Qt.rgba(0, 0, 0, 0.2) : Qt.rgba(1, 1, 1, 0.34)
        onWidthChanged: draw()
        onHeightChanged: draw()
        onKeyChanged: draw()
        Connections {
            target: Load
            function onFresh() {
                if (Load.now.step) slide.restart();
                graph.draw();
            }
        }
        Repeater { model: 3; Rectangle { required property int index; y: Math.round(graph.height * (index + 1) / 4); width: graph.width; height: 1; color: win.dim ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 50 / 255, 100 / 255, 0.15) } }
        Rectangle {
            anchors { fill: parent; margins: 1 }
            radius: 10
            color: "transparent"
            clip: true
            Shape {
                id: wave
                readonly property real step: graph.width / 59
                visible: graph.path !== "" && graph.tells
                width: graph.width + step; height: graph.height - 1
                preferredRendererType: Shape.CurveRenderer
                NumberAnimation on x { id: slide; from: 0; to: -wave.step; duration: 1000; running: false }
                ShapePath {
                    strokeColor: "transparent"
                    fillGradient: LinearGradient { y2: graph.height; GradientStop { position: 0; color: Qt.alpha(graph.pale, 0.95) } GradientStop { position: 1; color: Qt.alpha(graph.deep, 0.38) } }
                    PathSvg { path: graph.path ? graph.path + "V" + graph.height + "H" + Number(/^M([\d.-]+)/.exec(graph.path)[1]) + "Z" : "" }
                }
                ShapePath { strokeColor: win.dim ? graph.pale : graph.deep; strokeWidth: 2; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; PathSvg { path: graph.path } }
            }
        }
        Slab { anchors.fill: parent; radius: 11; dent: Qt.vector3d(1, 4, win.dim ? 0.45 : 0.2); ring: Qt.vector2d(1, win.dim ? 0.09 : 0.5) }
    }
    Item {
        id: page
        anchors { fill: parent; leftMargin: win.low ? 10 : 14; rightMargin: win.low ? 10 : 14; topMargin: win.low ? 8 : 12 }
        Words { x: 4; height: 26; size: 20; font.weight: Font.DemiBold; text: win.parts[win.part][0] }
        Words { visible: !win.cards.length; anchors { right: parent.right; rightMargin: 4 } height: 26; size: 20; font.weight: Font.DemiBold; text: win.part === "disk" && win.known ? win.speed(win.now.disk) : win.tell(win.part) }
        Words { id: line; visible: !win.low && text !== ""; x: 4; y: 26; width: parent.width - 8; height: 18; font.weight: Font.Normal; color: win.dim2; text: win.mood(win.part) }

        Column {
            id: made
            y: line.visible ? 48 : 30
            width: parent.width
            Repeater {
                model: win.inside.length // the lines stay when only their words change
                Item {
                    id: fact
                    required property int index
                    readonly property var one: win.inside[index] ?? { name: "", tell: "" }
                    width: made.width; height: 19
                    Words { x: 4; width: Math.min(implicitWidth, parent.width - 8 - (more.visible ? more.width + 12 : 0)); height: parent.height; text: fact.one.name }
                    Words { id: more; visible: implicitWidth < parent.width * 0.62; anchors { right: parent.right; rightMargin: 4 } height: parent.height; size: 12; font.weight: Font.Normal; color: win.dim2; text: fact.one.tell }
                }
            }
        }

        Row { // one graph, or one for each graphics card
            id: chart
            readonly property int many: Math.max(1, win.cards.length)
            y: win.low ? 34 : win.inside.length ? made.y + 7 + made.height : made.y + 4
            width: parent.width
            spacing: 12
            Repeater {
                model: chart.many
                Column {
                    id: side
                    required property int index
                    readonly property var card: win.cards[index] ?? null
                    width: (chart.width - (chart.many - 1) * chart.spacing) / chart.many
                    Item {
                        visible: side.card !== null
                        width: parent.width; height: win.low ? 19 : 40
                        Words { x: 4; width: parent.width - busy.width - 16; height: 20; font.weight: Font.DemiBold; text: !side.card ? "" : win.low || side.width < 230 ? win.short(side.card.where) : win.full(side.card) }
                        Words { id: busy; anchors { right: parent.right; rightMargin: 4 } height: 20; size: win.low ? 13 : 16; font.weight: Font.DemiBold; text: !side.card ? "" : side.card.busy < 0 ? "Not known" : Math.round(side.card.busy) + "%" }
                        Words { visible: !win.low; x: 4; y: 19; width: parent.width - 8; height: 17; size: 12; font.weight: Font.Normal; color: win.dim2; text: side.card ? win.fact(side.card).tell : "" }
                    }
                    Graph { width: parent.width; key: side.card ? "gpu:" + side.card.where : win.part; tells: side.card ? side.card.busy >= 0 : win.part !== "gpu" || win.now.gpu >= 0 }
                }
            }
        }
        Words { visible: !win.low; x: 4; y: chart.y + chart.height + 3; height: 16; size: 12; color: win.dim2; font.weight: Font.Normal; text: "A minute ago" }
        Words { visible: !win.low; anchors { right: parent.right; rightMargin: 4 } y: chart.y + chart.height + 3; height: 16; size: 12; color: win.dim2; font.weight: Font.Normal; text: "Now" }

        Item {
            id: heads
            y: chart.y + chart.height + (win.low ? 4 : 23)
            width: parent.width; height: 26
            Words { x: 8; height: 26; size: 12; font.weight: Font.DemiBold; color: win.dim2; text: "App" }
            Row {
                anchors { right: parent.right; rightMargin: 10 }
                Repeater {
                    model: win.columns
                    Press {
                        required property string modelData
                        width: modelData === win.part ? 128 : 84; height: 26
                        enabled: modelData !== "card"
                        name: enabled ? win.parts[modelData][0] : "Card"
                        onUsed: Load.part = modelData
                        Words { anchors.fill: parent; horizontalAlignment: Text.AlignRight; size: 12; font { weight: Font.DemiBold; underline: parent.activeFocus } color: parent.modelData === win.part || parent.containsMouse ? win.ink : win.dim2; text: parent.name }
                    }
                }
            }
        }
        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: heads.bottom; bottom: parent.bottom }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            bottomMargin: 10
            model: lines
            HoverHandler {
                property point was
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onPointChanged: if (hovered && point.scenePosition !== was) { was = point.scenePosition; still.restart(); } // it also tells when only the rows have moved
            }
            move: Transition { NumberAnimation { property: "y"; duration: 260; easing.type: Easing.OutCubic } }
            moveDisplaced: Transition { NumberAnimation { property: "y"; duration: 260; easing.type: Easing.OutCubic } }
            displaced: Transition { NumberAnimation { property: "y"; duration: 200; easing.type: Easing.OutCubic } }
            delegate: Press {
                id: one
                required property string key
                readonly property var row: win.rows[key] ?? { name: "", id: key, mem: 0, cpu: 0, gpu: 0, disk: 0, net: 0, windows: true }
                readonly property bool chosen: win.pick === key
                width: ListView.view.width; height: win.low ? 28 : 32
                name: row.name
                Accessible.name: row.name + ", " + win.columns.map(k => (win.parts[k]?.[0] ?? "Card") + " " + win.cell(row, k)).join(", ")
                onUsed: { win.closed = null; win.pick = chosen ? "" : key }
                onDoubleClicked: if (row.windows) Load.show(key)
                Keys.onDeletePressed: if (chosen) win.shut(row)
                Slab { anchors.fill: parent; radius: 10; visible: one.chosen; high: win.dim ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.72); base: win.dim ? high : Qt.rgba(1, 1, 1, 0.42); ring: Qt.vector2d(1, win.dim ? 0.24 : 0.95); drop: win.dim ? Qt.vector3d(0, 0, 0) : Qt.vector3d(1, 5, 0.2) }
                Rectangle { anchors.fill: parent; radius: 10; visible: one.lit && !one.chosen; color: Qt.rgba(1, 1, 1, win.dim ? 0.07 : 0.34) }
                Image { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(64, 64); mipmap: true; source: win.picture(one.row) }
                Words { id: called; x: 40; height: parent.height; width: Math.min(implicitWidth, cells.x - x - 6); text: one.row.name }
                Words { visible: !win.thin && !one.row.windows && one.row.id !== "glos" && (!win.cards.length || implicitWidth <= width); x: called.x + called.width + 8; height: parent.height; width: cells.x - x - 6; size: 12; color: win.dim2; text: "in the background" }
                Row {
                    id: cells
                    anchors { right: parent.right; rightMargin: 10 }
                    Repeater {
                        model: win.columns
                        Item {
                            id: cell
                            required property string modelData
                            readonly property bool main: modelData === win.part
                            width: main ? 128 : 84; height: one.height
                            Slab {
                                visible: cell.main
                                x: 13; anchors.verticalCenter: parent.verticalCenter
                                width: 48; height: 7
                                high: win.dim ? Qt.rgba(0, 0, 0, 0.32) : Qt.rgba(0, 60 / 255, 120 / 255, 0.14); dent: Qt.vector3d(1, 1.5, 0.25)
                                Slab {
                                    property real share: Math.min(1, one.row[win.part] / win.peak)
                                    Behavior on share { NumberAnimation { duration: 500 } }
                                    visible: width >= 2
                                    width: 48 * share; height: 7; radius: Math.min(3.5, width / 2)
                                    high: win.parts[win.part][2]; base: win.parts[win.part][1]; lit: Qt.vector3d(1, 0, 0.5)
                                }
                            }
                            Words { anchors.fill: parent; horizontalAlignment: Text.AlignRight; font.weight: cell.main ? Font.DemiBold : Font.Medium; text: win.cell(one.row, cell.modelData) }
                        }
                    }
                }
            }
            Words { visible: win.known && list.count === 0; x: 8; y: 14; width: parent.width - 16; font.weight: Font.Normal; color: win.dim2; text: "No running app is called \u201c" + search.text.trim() + "\u201d." }
        }
        ScrollMark { view: list; anchors.rightMargin: -9; y: list.y + 4 + (list.height - height - 8) * Math.max(0, Math.min(1, list.contentY / Math.max(1, list.contentHeight - list.height))) }
    }
    Acts { id: menu; parent: win.contentItem }
    Ask { id: ask; parent: win.contentItem; onAsked: Own.toFront() }
}
