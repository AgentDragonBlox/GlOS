import GlOS
import QtQuick
import QtQuick.Shapes

// Calendar: a month, a week or a year on frosted glass. Events are typed in plain words.
AppWindow {
    id: win

    title: "Calendar"
    width: 831; height: 531
    minimumWidth: 450; minimumHeight: 330
    visible: true
    readonly property bool thin: width < 600
    readonly property bool low: height < 420
    readonly property bool bar: Settings.all.calendarBar ?? true
    // Whose public holidays are shown. Without a choice it is the country that the clock is set to.
    readonly property var lands: Diary.countries()
    readonly property string land: Settings.all.calendarCountry || Diary.countryHere()
    Binding { target: Diary; property: "country"; value: Settings.all.calendarCountry ?? "" }
    Binding { target: Diary; property: "twelve"; value: When.twelve }
    function pickLand(): void { menu.show(lands.map(c => ({ name: c.name, tick: c.code === land, go: () => Settings.set("calendarCountry", c.code === Diary.countryHere() ? "" : c.code) })), width - 266, 47) }
    readonly property bool sunday: Settings.all.calendarSunday ?? false
    paneLeft: thin ? 56 : 190 + Math.round(Math.max(0, Math.min(60, (width - 1000) * 0.15))) // whole names in a large window
    paneBottom: bar ? (low ? 46 : 58) : 10

    readonly property color dim2: dim ? "#c3ced7" : "#223d56"
    readonly property color faint: dim ? "#b1bdc7" : "#304a63"
    readonly property color line: dim ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 50 / 255, 100 / 255, 0.2)
    readonly property color card: dim ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.62)
    readonly property var kinds: ({ me: ["Personal", "#1767b4", "#3ba2f0"], study: ["Study", "#6a45c4", "#9a78ec"], fam: ["Family", "#a84e0b", "#f5963c"], hol: ["Holidays", "#b8324a", "#f0647c"] })
    readonly property var dayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    // ---- What is shown
    property string view: "month"
    property int at: Diary.today // the chosen day
    property string pick // the chosen event
    property string changing // the event whose words are in the field
    property bool all: false // and whether that is about every time it happens
    property string kind // chosen for the event being typed
    property var gone: null // { name } of what was just removed, or { added } of how many a file brought
    property string said // a short message in the bar
    readonly property var off: Settings.all.calendarOff ?? []
    readonly property int today: Diary.today
    readonly property var here: Diary.parts(at)
    property int version: 0
    Connections { target: Diary; function onChanged() { win.version++ } }
    onTodayChanged: if (at === today - 1 && !pick) at = today

    function start(n: int): int { return n - (Diary.parts(n).w - (sunday ? 0 : 1) + 7) % 7 }
    function seen(from: int, to: int): var { version; return Diary.between(from, to).filter(e => !off.includes(e.kind)) }
    function clock(m: int): string { return When.minutes(m) }
    function full(n: int): string { const p = Diary.parts(n); return dayNames[p.w] + " " + p.d + " " + monthNames[p.m - 1] + (p.y === Diary.parts(today).y ? "" : " " + p.y) }
    function near(n: int): string { const p = Diary.parts(n); return n === today ? "Today" : n === today + 1 ? "Tomorrow" : n > today && n < today + 7 ? dayNames[p.w] : p.d + " " + monthNames[p.m - 1] }
    function count(n: int): string { const c = seen(n, n).length; return c === 0 ? "Nothing planned" : c === 1 ? "1 event" : c + " events" }

    readonly property var draft: { version; return field.text.trim() ? Diary.read(field.text, at) : null }
    readonly property string draftKind: draft ? kind || draft.kind : ""
    readonly property var picked: { version; if (!pick) return null; if (pick.startsWith("holiday@")) { const n = parseInt(pick.slice(8)); const h = Diary.between(n, n).find(e => e.key === pick); return h ? Object.assign({ when: full(n) + ", all day" }, h) : null } const a = Diary.about(pick); return a.key ? a : null }
    readonly property int mark: draft ? draft.from : at

    // ---- What can be done
    function clear(): void { gone = null; said = "" }
    function go(n: int): void { clear(); pick = ""; at = n }
    function open(e: var, n: int): void { clear(); if (changing) stop(); at = n; pick = e.key }
    function type(): void { field.input.forceActiveFocus(); }
    function stop(): void { field.text = ""; kind = ""; changing = "" }
    function step(d: int): void {
        if (view === "week") return go(at + 7 * d);
        if (view === "year") return go(Diary.day(here.y + d, here.m, 1));
        const n = Math.min(Diary.day(here.y, here.m + d, here.d), Diary.day(here.y, here.m + d + 1, 0)), t = Diary.parts(today), p = Diary.parts(n);
        go(p.m === t.m && p.y === t.y ? today : n);
    }
    function now(): void { go(today); if (view === "year") view = "month" }
    function add(): void {
        if (!draft?.name) return type();
        clear();
        const key = changing ? Diary.change(changing, field.text, kind, all) : Diary.add(field.text, at, kind);
        if (!key) { said = Diary.trouble || "That could not be saved."; return }
        const e = Diary.about(key), k = e.kind;
        stop();
        if (off.includes(k)) Settings.set("calendarOff", off.filter(x => x !== k));
        if (e.key) { at = e.from; pick = key }
        if (view === "year") view = "month";
        grid.forceActiveFocus();
    }
    function edit(): void {
        if (!picked || picked.fixed) return;
        const key = pick, begin = every => { all = every; field.text = Diary.words(key, every); kind = picked?.kind ?? ""; changing = key; type(); field.input.cursorPosition = 0 };
        if (!picked.repeats) return begin(true);
        ask.show("Change \u201c" + picked.name + "\u201d", "It happens more than once.", [{ name: "Cancel" }, { name: "Every time", go: () => begin(true) }, { name: "Only this one", blue: true, go: () => begin(false) }]);
    }
    function remove(): void {
        if (!picked || picked.fixed) return;
        const key = pick, name = picked.name, off = which => { Diary.remove(key, which); pick = ""; if (Diary.trouble) said = Diary.trouble; else gone = { name: name } };
        if (!picked.repeats) return off("all");
        ask.show("Remove \u201c" + name + "\u201d", "It happens more than once.", [{ name: "Cancel" }, { name: "Every time", go: () => off("all") }, { name: "This one and later", go: () => off("later") }, { name: "Only this one", blue: true, go: () => off("one") }]);
    }
    function swap(): void { const l = ["me", "study", "fam"], next = l[(l.indexOf(draft ? draftKind : picked.kind) + 1) % 3]; if (draft) kind = next; else Diary.setKind(pick, next) }
    function takeIn(path: string): void {
        const f = Diary.look(path);
        if (!f.count) return ask.show("\u201c" + f.name + "\u201d has no events", "It may be damaged, or not a calendar.", [{ name: "OK", blue: true }]);
        if (!f.fresh) return ask.show("These events are in your calendar already", "\u201c" + f.name + "\u201d", [{ name: "Put them back as in the file", go: () => take(path) }, { name: "Leave them", blue: true }]);
        ask.show(f.count === 1 ? "Add \u201c" + f.first + "\u201d to your calendar?" : "Add " + f.count + " events to your calendar?", "From \u201c" + f.name + "\u201d", [{ name: "Cancel" }, { name: "Add", blue: true, go: () => take(path) }]);
    }
    function take(path: string): void { const n = Diary.look(path).count, key = Diary.bring(path), e = key ? Diary.about(key) : {}; if (e.key) { view = "month"; at = e.from; pick = ""; gone = { name: "", added: n } } else said = Diary.trouble }
    Component.onCompleted: {
        if (Diary.trouble) said = Diary.trouble;
        for (const a of Qt.application.arguments.slice(1)) if (/^\d{4}-\d\d-\d\d$/.test(a)) at = Diary.day(...a.split("-").map(Number)); else if (a) takeIn(a.startsWith("file:") ? decodeURIComponent(a.replace(/^file:\/\//, "")) : a);
        if (!ask.open) grid.forceActiveFocus();
    }
    onViewChanged: Qt.callLater(() => { if (!field.input.activeFocus && !ask.open) grid.forceActiveFocus() })
    Shortcut { sequences: ["Ctrl+N"]; onActivated: win.type() }
    Shortcut { sequences: [StandardKey.Undo]; enabled: win.gone !== null; onActivated: win.undo() }
    Shortcut { sequence: "Ctrl+T"; onActivated: win.now() }
    function undo(): void { const key = Diary.undo(); gone = null; const e = key ? Diary.about(key) : {}; if (!e.key) pick = ""; else { pick = key; at = e.from } }

    // ---- Small parts
    component Words: Text { property real size: 13; color: win.ink; textFormat: Text.PlainText; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter; font { family: "Inter Variable"; pixelSize: size; weight: Font.Medium; features: ({ tnum: 1 }) } }
    component Bead: Slab {
        property string of
        width: 8; height: width; radius: width / 2
        high: win.kinds[of]?.[2] ?? "transparent"
        spotHue: Qt.rgba(1, 1, 1, 0.95); spot: Qt.vector4d(width * 0.36, width * 0.26, width * 0.45, width * 0.45)
    }
    component Round: Press { // on the frosted pane
        id: round
        property alias path: sign.path
        height: 28; width: sign.path ? 28 : label.implicitWidth + 28
        Rectangle { anchors.fill: parent; radius: 14; color: round.lit ? (win.dim ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.9)) : win.card }
        Glyph { id: sign; anchors.centerIn: parent; size: 14; thick: 2.4; color: win.ink }
        Words { id: label; visible: !sign.path; anchors.centerIn: parent; font.weight: Font.DemiBold; text: sign.path ? "" : round.name }
    }
    component DayNumber: Item { // a day's number; today is on a blue ball
        property int day
        property bool out: false
        property int number: Diary.parts(day).d
        width: 22; height: 22
        Slab { anchors.fill: parent; radius: 11; visible: parent.day === win.today; glossy: true; high: "#53b1f5"; upper: "#2487dc"; lower: "#0b66bd"; base: "#2b8fe0"; lit: Qt.vector3d(1, 0, 0.7); drop: Qt.vector3d(1, 3, 0.35) }
        Words { anchors.centerIn: parent; text: parent.number; color: parent.day === win.today ? "white" : parent.out ? win.faint : win.ink; font.weight: parent.day === win.today ? Font.DemiBold : Font.Medium }
    }
    component Strip: Item { // an event that lasts all day, as a slab; it may run on past either end
        id: strip
        property var event
        property bool begins: true
        property bool ends: true
        signal used
        signal twice
        height: 18
        Rectangle {
            id: body
            anchors.fill: parent
            topLeftRadius: strip.begins ? 7 : 0; bottomLeftRadius: topLeftRadius; topRightRadius: strip.ends ? 7 : 0; bottomRightRadius: topRightRadius
            color: win.kinds[strip.event.kind][1]
            border { width: win.pick === strip.event.key ? 1.5 : 0; color: "white" }
            Rectangle { width: parent.width; height: 9; topLeftRadius: body.topLeftRadius; topRightRadius: body.topRightRadius; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.2) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.07) } } }
        }
        Words { anchors { fill: parent; leftMargin: 7; rightMargin: 4 } size: 12; font.weight: Font.DemiBold; color: "white"; text: strip.event.name }
        Press { anchors.fill: parent; activeFocusOnTab: false; name: strip.event.name; onUsed: strip.used(); onDoubleClicked: strip.twice() }
    }
    component Chosen: Slab {
        radius: 10
        high: win.dim ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.72); base: win.dim ? high : Qt.rgba(1, 1, 1, 0.42)
        ring: Qt.vector2d(1, win.dim ? 0.3 : 0.95); drop: win.dim ? Qt.vector3d(0, 0, 0) : Qt.vector3d(1, 5, 0.2)
    }

    // ---- Around the middle
    frame: [
        BackButton { x: 12; y: 9; size: 24; thick: 2.4; name: "New event"; path: Icons.plus; onUsed: win.type() },
        GlassText { visible: !win.thin; x: 57; y: 9; width: 128; height: 34; size: 14; weight: Font.DemiBold; text: "Calendar" },
        Field {
            id: field
            x: win.paneLeft; y: 11
            width: Math.min(340, win.width - x - 160)
            path: Icons.pen
            hint: win.thin ? "Add an event" : "Add an event, like \u201cDinner on Friday at 7\u201d"
            onTyped: { win.clear(); win.pick = ""; if (!text.trim()) win.stop() }
            onAccepted: win.add()
            onEscaped: { win.stop(); grid.forceActiveFocus() }
        },
        GlassKey {
            x: win.width - 150; y: 11; name: "More"; size: 18; thick: 3.4; path: Icons.more
            onUsed: menu.show([{ name: "Go to today", go: win.now }, ...(win.thin ? [{ name: "Week", tick: win.view === "week", go: () => win.view = "week" }, { name: "Month", tick: win.view === "month", go: () => win.view = "month" }] : []), { name: "Start weeks on Sunday", tick: win.sunday, go: () => Settings.set("calendarSunday", !win.sunday) }, { name: "Holidays in\u2026", key: win.lands.find(c => c.code === win.land)?.name ?? "no country", go: win.pickLand }, { name: "Details bar", tick: win.bar, go: () => Settings.set("calendarBar", !win.bar) }, { name: "Remind me 10 minutes before", tick: Settings.all.calendarRemind ?? true, go: () => Settings.set("calendarRemind", !(Settings.all.calendarRemind ?? true)) }, { name: "Save a copy in Documents", line: true, go: () => { const n = Diary.copy(); win.said = n ? "Saved as \u201c" + n + "\u201d in Documents" : "That could not be saved. The disk may be full." } }], win.width - 266, 47)
        },
        Flickable {
            x: 10; y: 52
            width: win.thin ? 36 : win.paneLeft - 20; height: win.height - y - 10
            contentHeight: rail.height
            clip: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: rail
                width: parent.width
                spacing: 2
                Repeater {
                    model: ["me", "study", "fam", "hol"]
                    Press {
                        id: way
                        required property string modelData
                        readonly property bool on: !win.off.includes(modelData)
                        width: rail.width; height: 31
                        opacity: on ? 1 : 0.72
                        name: win.kinds[modelData][0]
                        Accessible.role: Accessible.CheckBox
                        Accessible.checked: on
                        onUsed: Settings.set("calendarOff", on ? [...win.off, modelData] : win.off.filter(k => k !== modelData))
                        Rectangle { anchors.fill: parent; radius: 10; visible: way.lit; color: Qt.rgba(1, 1, 1, Look.dim ? 0.14 : 0.36) }
                        Slab {
                            x: win.thin ? 9 : 8; anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18; radius: 6
                            glossy: way.on
                            readonly property color hue: win.kinds[way.modelData][2]
                            high: way.on ? Qt.tint(hue, Qt.rgba(1, 1, 1, 0.5)) : Tone.field; upper: way.on ? Qt.tint(hue, Qt.rgba(1, 1, 1, 0.08)) : high; lower: way.on ? hue : high; base: lower
                            lit: way.on ? Qt.vector3d(1, 0, 0.7) : Qt.vector3d(0, 0, 0); dent: way.on ? Qt.vector3d(0, 0, 0) : Qt.vector3d(1, 3, 0.3); drop: way.on ? Qt.vector3d(1, 2, 0.25) : Qt.vector3d(0, 0, 0)
                            Glyph { visible: way.on; anchors.centerIn: parent; size: 12; thick: 4; path: Icons.tick }
                        }
                        GlassText { visible: !win.thin; x: 36; width: win.paneLeft - 60; height: parent.height; text: way.name }
                    }
                }
                Item { visible: !win.thin && soon.count > 0; width: rail.width; height: 32; GlassText { x: 9; y: 11; width: 150; height: 18; weight: Font.DemiBold; text: "Coming up" } }
                Repeater {
                    id: soon
                    model: {
                        if (win.thin) return [];
                        const once = new Set(), now = Diary.minute, l = [];
                        for (const e of win.seen(win.today, win.today + 400)) {
                            if (once.has(e.id) || e.from < win.today || (e.from === win.today && e.at >= 0 && e.at + e.length <= now)) continue;
                            once.add(e.id); l.push(e);
                            if (l.length === Math.max(1, Math.min(12, Math.floor((win.height - 230) / 44)))) break;
                        }
                        return l;
                    }
                    Press {
                        id: next
                        required property var modelData
                        width: rail.width; height: 42
                        name: modelData.name
                        onUsed: { win.open(modelData, modelData.from); if (win.view === "year") win.view = "month" }
                        Slab { anchors.fill: parent; radius: 11; visible: win.pick === next.modelData.key; high: Tone.plate; lit: Qt.vector3d(1, 0, 0.5); drop: Qt.vector3d(1, 4, 0.14) }
                        Rectangle { anchors.fill: parent; radius: 11; visible: next.lit && win.pick !== next.modelData.key; color: Qt.rgba(1, 1, 1, Look.dim ? 0.14 : 0.36) }
                        Bead { x: 12; y: 8; width: 10; of: next.modelData.kind }
                        GlassText { x: 36; y: 5; width: win.paneLeft - 60; height: 16; text: next.modelData.name }
                        GlassText { x: 36; y: 21; width: win.paneLeft - 60; height: 16; size: 12; text: win.near(next.modelData.from) + (next.modelData.at < 0 ? "" : ", " + win.clock(next.modelData.at)) }
                    }
                }
            }
        },
        Item {
            id: foot
            visible: win.bar
            x: win.paneLeft + 4; y: win.height - win.paneBottom
            width: win.width - x - 10; height: win.paneBottom
            readonly property var about: win.draft ?? win.picked
            readonly property string of: win.draft ? win.draftKind : win.picked?.kind ?? ""
            readonly property bool plain: !about && !win.gone && !win.said
            Item { // a page of a calendar
                id: leaf
                readonly property real k: (win.low ? 32 : 42) / 42
                width: 42 * k; height: width
                anchors.verticalCenter: parent.verticalCenter
                Shape {
                    preferredRendererType: Shape.CurveRenderer
                    transform: Scale { xScale: leaf.k; yScale: leaf.k }
                    ShapePath { strokeColor: "#7d93a5"; strokeWidth: 0.8; fillGradient: LinearGradient { y1: 4; y2: 39; GradientStop { position: 0; color: "#ffffff" } GradientStop { position: 1; color: "#d9e6ef" } } PathSvg { path: "M11 4h20a8 8 0 0 1 8 8v19a8 8 0 0 1-8 8H11a8 8 0 0 1-8-8V12a8 8 0 0 1 8-8z" } }
                    ShapePath { strokeColor: "transparent"; fillColor: foot.of ? win.kinds[foot.of][1] : "#d23b4e"; PathSvg { path: "M3.4 15v-3a8 8 0 0 1 8-7.6h19.2a8 8 0 0 1 8 7.6v3z" } }
                    ShapePath { strokeColor: "transparent"; fillGradient: LinearGradient { y1: 4.4; y2: 15; GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.55) } GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.12) } GradientStop { position: 0.51; color: Qt.rgba(1, 1, 1, 0) } } PathSvg { path: "M3.4 15v-3a8 8 0 0 1 8-7.6h19.2a8 8 0 0 1 8 7.6v3z" } }
                }
                Text { x: 0; width: parent.width; y: 15 * leaf.k; height: 23 * leaf.k; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; color: "#1d3347"; text: Diary.parts(win.draft ? win.draft.from : win.at).d; font { family: "Inter Variable"; pixelSize: 17 * leaf.k; weight: Font.DemiBold } }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: leaf.width + 10; width: keys.x - 10 - x
                GlassText { width: parent.width; height: 17; size: 14; weight: Font.DemiBold; text: win.said || (win.gone ? (win.gone.added ? "Added " + (win.gone.added > 1 ? win.gone.added + " events" : "1 event") : "Removed \u201c" + win.gone.name + "\u201d") : foot.about ? foot.about.name || "New event" : win.full(win.at)) }
                GlassText { width: parent.width; height: 17; text: win.said ? win.full(win.at) : win.gone ? (win.gone.added ? "Changed your mind? You can take " + (win.gone.added > 1 ? "them" : "it") + " out again." : "Changed your mind? You can put it back.") : foot.about ? foot.about.when + (win.draft && !win.draft.name ? ", now give it a name" : "") : (win.at === win.today ? "Today, " + win.count(win.at).toLowerCase() : win.count(win.at)) }
            }
            Row {
                id: keys
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 10
                Press {
                    visible: !win.thin && foot.of !== "" && !win.gone && !win.said
                    enabled: foot.of !== "hol"
                    width: tag.implicitWidth + 42; height: 30
                    name: win.kinds[foot.of]?.[0] ?? ""
                    Accessible.description: "Change calendar"
                    onUsed: win.swap()
                    Slab { anchors.fill: parent; radius: 15; high: parent.lit && parent.enabled ? Qt.rgba(1, 1, 1, Look.dim ? 0.28 : 0.72) : Tone.plate; lit: Qt.vector3d(1, 0, 0.65); drop: Qt.vector3d(1, 4, 0.16) }
                    Bead { x: 11; anchors.verticalCenter: parent.verticalCenter; width: 10; of: foot.of }
                    GlassText { id: tag; x: 29; height: parent.height; weight: Font.DemiBold; text: parent.name }
                }
                GlassButton { visible: !win.draft && win.picked !== null && !win.picked.fixed && !win.gone && !win.said; name: "Change"; onUsed: win.edit() }
                GlassButton { visible: !win.draft && win.picked !== null && !win.picked.fixed && !win.gone && !win.said; name: "Remove"; onUsed: win.remove() }
                GlassButton { visible: foot.plain; name: "New event"; onUsed: win.type() }
                GlassButton { visible: win.gone !== null; blue: true; name: "Undo"; onUsed: win.undo() }
                GlassButton { visible: win.said !== ""; name: "OK"; onUsed: win.said = "" }
                GlassButton { visible: win.draft !== null && !win.gone && !win.said; blue: true; width: 78; enabled: !!win.draft?.name; name: win.changing ? "Save" : "Add"; onUsed: win.add() }
            }
        }
    ]

    // ---- The middle
    FocusScope {
        id: grid
        anchors { fill: parent; leftMargin: win.low ? 10 : 14; rightMargin: win.low ? 10 : 14; topMargin: win.low ? 8 : 12; bottomMargin: win.low ? 6 : 10 }
        Keys.onPressed: event => {
            const d = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 }[event.key];
            if (d && !(event.modifiers & Qt.ControlModifier)) win.go(win.at + d);
            else if (d) win.step(Math.sign(d));
            else if (event.key === Qt.Key_PageUp) win.step(-1);
            else if (event.key === Qt.Key_PageDown) win.step(1);
            else if (event.key === Qt.Key_Home) win.now();
            else if (event.key === Qt.Key_Delete && win.picked) win.remove();
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) win.picked && !win.picked.fixed ? win.edit() : win.type();
            else if (event.key === Qt.Key_Escape) win.go(win.at);
            else if (event.text > " " && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) { field.text = event.text; win.pick = ""; win.clear(); win.type(); field.input.cursorPosition = 1 }
            else return;
            event.accepted = true;
        }
        // Turning the wheel turns the pages, one at a time.
        WheelHandler { property real sum: 0; onWheel: event => { sum += event.angleDelta.y || -event.angleDelta.x; if (Math.abs(sum) >= 120) { win.step(sum > 0 ? -1 : 1); sum = 0 } } }

        Press {
            id: title
            x: -4; width: Math.min(name2.implicitWidth + (win.view === "year" ? 17 : 35), top.x + 4 - 8); height: 30
            name: "Show the whole year"
            enabled: win.view !== "year"
            onUsed: { win.pick = ""; win.view = "year" }
            Rectangle { anchors.fill: parent; radius: 10; visible: title.lit && title.enabled; color: Qt.rgba(1, 1, 1, win.dim ? 0.08 : 0.34) }
            Words {
                id: name2
                readonly property int w0: win.start(win.at)
                readonly property var a: Diary.parts(w0)
                readonly property var b: Diary.parts(w0 + 6)
                x: 8; width: parent.width - (win.view === "year" ? 12 : 30); height: 30; size: 20; font { weight: Font.DemiBold; letterSpacing: -0.2 }
                text: win.view === "year" ? win.here.y : win.view === "week" ? a.d + (a.m !== b.m ? " " + win.monthNames[a.m - 1].slice(0, 3) : "") + " to " + b.d + " " + (win.thin || a.m !== b.m ? win.monthNames[b.m - 1].slice(0, 3) : win.monthNames[b.m - 1]) + (win.thin ? "" : " " + b.y) : (win.thin ? win.monthNames[win.here.m - 1].slice(0, 3) : win.monthNames[win.here.m - 1]) + " " + win.here.y
            }
            Glyph { visible: win.view !== "year"; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter; verticalCenterOffset: 1 } size: 14; thick: 3; color: win.dim2; path: "M5 9l7 7 7-7" }
        }
        Row {
            id: top
            anchors.right: parent.right
            y: 1
            spacing: 6
            Round { visible: !win.thin; name: "Today"; onUsed: win.now() }
            Round { name: "Previous"; path: "M14 6l-6 6 6 6"; onUsed: win.step(-1) }
            Round { name: "Next"; path: "M10 6l6 6-6 6"; onUsed: win.step(1) }
            Item { visible: !win.thin; width: 0; height: 1 }
            Slab {
                visible: !win.thin
                width: two.width + 4; height: 28; radius: 14
                high: win.dim ? Qt.rgba(0, 0, 0, 0.24) : Qt.rgba(0, 60 / 255, 110 / 255, 0.12)
                Row {
                    id: two
                    x: 2; y: 2
                    Repeater {
                        model: ["Week", "Month"]
                        Press {
                            id: seg
                            required property string modelData
                            readonly property bool on: win.view === modelData.toLowerCase()
                            width: word.implicitWidth + 26; height: 24
                            name: modelData
                            onUsed: win.view = modelData.toLowerCase()
                            Slab { anchors.fill: parent; radius: 12; visible: seg.on; high: win.dim ? Qt.rgba(1, 1, 1, 0.2) : "white"; base: win.dim ? high : "#e6f4fd"; lit: Qt.vector3d(1, 0, win.dim ? 0.3 : 0.95); drop: Qt.vector3d(1, 3, 0.24) }
                            Words { id: word; anchors.centerIn: parent; font.weight: Font.DemiBold; font.underline: seg.activeFocus; text: seg.modelData }
                        }
                    }
                }
            }
        }

        // ---- Month
        Loader {
            anchors { fill: parent; topMargin: 38 }
            active: win.view === "month"
            sourceComponent: Item {
                id: month
                readonly property int first: win.start(Diary.day(win.here.y, win.here.m, 1))
                readonly property int weeks: Math.ceil((Diary.day(win.here.y, win.here.m + 1, 1) - first) / 7)
                readonly property real tall: (height - 21) / weeks
                readonly property real wide: width / 7
                readonly property int fit: Math.floor((tall - 29) / 19)
                readonly property bool dots: fit < 1 || wide < 60
                // Each week: its events laid in lanes, so one that lasts for days stays on one line.
                readonly property var rows: {
                    const all = win.seen(first, first + weeks * 7 - 1);
                    return Array.from({ length: weeks }, (_, w) => {
                        const a = first + w * 7, b = a + 6, lanes = [], more = [0, 0, 0, 0, 0, 0, 0], many = [0, 0, 0, 0, 0, 0, 0], kinds = [[], [], [], [], [], [], []], bits = [];
                        // One with an hour that ends in the small hours belongs to the day it began.
                        const last = e => e.at >= 0 && e.to === e.from + 1 && (e.at + e.length) % 1440 <= 360 ? e.from : e.to;
                        const list = all.filter(e => e.from <= b && last(e) >= a).map(e => ({ e: e, c0: Math.max(0, e.from - a), c1: Math.min(6, last(e) - a), begins: e.from >= a, ends: last(e) <= b, solid: e.at < 0 || last(e) > e.from }));
                        list.sort((p, q) => (q.e.to > q.e.from && q.solid) - (p.e.to > p.e.from && p.solid) || p.c0 - q.c0 || p.e.at - q.e.at);
                        for (const s of list) {
                            let lane = 0;
                            while ((lanes[lane] ?? []).some(o => o.c0 <= s.c1 && o.c1 >= s.c0)) lane++;
                            if (!lanes[lane]) lanes[lane] = []; lanes[lane].push(s); s.lane = lane;
                            for (let c = s.c0; c <= s.c1; c++) { many[c]++; kinds[c].push(s.e.kind); if (lane >= month.fit) more[c]++; }
                            if (lane < month.fit) bits.push(s);
                        }
                        return { a: a, bits: bits, more: more, many: many, kinds: kinds };
                    });
                }
                Row { Repeater { model: 7; Words { required property int index; leftPadding: 9; width: month.wide; height: 15; size: 12; font.weight: Font.DemiBold; color: win.dim2; text: win.dayNames[(index + (win.sunday ? 0 : 1)) % 7].slice(0, 3) } } }
                Repeater {
                    model: month.weeks
                    Item {
                        id: week
                        required property int index
                        readonly property var row: month.rows[index] ?? { a: 0, bits: [], more: [], many: [], kinds: [] }
                        y: 21 + index * month.tall; width: month.width; height: month.tall
                        Rectangle { visible: week.index > 0; width: parent.width; height: 1; color: win.line }
                        Repeater {
                            model: 7
                            Press {
                                id: cell
                                required property int index
                                readonly property int day: week.row.a + index
                                x: index * month.wide + 1; y: 3; width: month.wide - 2; height: month.tall - 5
                                activeFocusOnTab: false
                                name: win.full(day) + (week.row.many[index] ? ", " + win.count(day) : "")
                                onUsed: win.go(day)
                                onDoubleClicked: win.type()
                                Chosen { anchors.fill: parent; visible: win.mark === cell.day }
                                Rectangle { anchors.fill: parent; radius: 10; visible: cell.containsMouse && win.mark !== cell.day; color: Qt.rgba(1, 1, 1, win.dim ? 0.05 : 0.22) }
                                DayNumber { x: 4; y: 3; day: cell.day; out: Diary.parts(cell.day).m !== win.here.m }
                                Row { visible: month.dots; x: 6; y: 26; spacing: 2; Repeater { model: month.dots ? (week.row.kinds[cell.index] ?? []).slice(0, 4) : []; Bead { required property string modelData; width: 7; of: modelData } } }
                            }
                        }
                        Repeater { // how many more there are than fit; a press lists them all
                            model: month.dots ? [] : week.row.more
                            Press {
                                id: extra
                                required property int index
                                required property int modelData
                                visible: modelData > 0
                                x: (index + 1) * month.wide - width - 3; y: 5; width: 30; height: 20
                                name: "Show all " + week.row.many[index] + " events"
                                activeFocusOnTab: false
                                onUsed: { const n = week.row.a + index, p = mapToItem(win.contentItem, 0, 22); win.go(n); menu.show(win.seen(n, n).map(e => ({ name: e.name, key: e.at < 0 ? "all day" : win.clock(e.at), go: () => win.open(e, n) })), p.x - 60, p.y) }
                                Words { anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } size: 12; color: extra.containsMouse ? win.ink : win.dim2; text: "+" + extra.modelData }
                            }
                        }
                        Repeater {
                            model: month.dots ? [] : week.row.bits
                            Item {
                                id: bit
                                required property var modelData
                                readonly property var s: modelData
                                x: s.c0 * month.wide + (s.begins ? 3 : 0); y: 29 + s.lane * 19; height: 18
                                width: (s.c1 + 1) * month.wide - (s.ends ? 3 : 0) - x
                                Strip { visible: bit.s.solid; anchors.fill: parent; event: bit.s.e; begins: bit.s.begins; ends: bit.s.ends; onUsed: win.open(event, Math.max(event.from, week.row.a)); onTwice: win.edit() }
                                Press {
                                    visible: !bit.s.solid
                                    anchors.fill: parent
                                    activeFocusOnTab: false
                                    name: bit.s.e.name + ", " + win.clock(Math.max(0, bit.s.e.at))
                                    onUsed: win.open(bit.s.e, bit.s.e.from)
                                    onDoubleClicked: win.edit()
                                    Rectangle { anchors.fill: parent; radius: 7; color: parent.containsMouse ? Qt.rgba(1, 1, 1, win.dim ? 0.1 : 0.5) : "transparent"; border { width: win.pick === bit.s.e.key ? 1.5 : 0; color: win.kinds[bit.s.e.kind][2] } }
                                    Bead { x: 3; y: 5; of: bit.s.e.kind }
                                    Words { x: 16; width: parent.width - 17; height: 18; size: 12; text: bit.s.e.name; color: Diary.parts(bit.s.e.from).m !== win.here.m ? win.dim2 : win.ink }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- Week
        Loader {
            anchors { fill: parent; topMargin: 38 }
            active: win.view === "week"
            sourceComponent: Item {
                id: week
                readonly property int first: win.start(win.at)
                readonly property var list: win.seen(first, first + 6)
                readonly property var whole: { // across the top
                    const lanes = [], out = [];
                    for (const e of list.filter(e => e.at < 0 || e.length >= 1440).sort((p, q) => q.to - q.from - p.to + p.from || list.indexOf(p) - list.indexOf(q))) {
                        const s = { e: e, c0: Math.max(0, e.from - first), c1: Math.min(6, e.to - first), begins: e.from >= first, ends: e.to <= first + 6 };
                        let lane = 0;
                        while ((lanes[lane] ?? []).some(o => o.c0 <= s.c1 && o.c1 >= s.c0)) lane++;
                        if (!lanes[lane]) lanes[lane] = []; lanes[lane].push(s); s.lane = lane; out.push(s);
                    }
                    return { bits: out, lanes: lanes.length };
                }
                readonly property var hours: { // one that runs past midnight shows on both days, unless little is left of it
                    const out = [];
                    for (const e of list) if (e.at >= 0 && e.length < 1440) {
                        const end = e.at + e.length;
                        if (e.from >= first) out.push({ e: e, day: e.from - first, a: e.at, b: Math.min(1440, end) });
                        if (end > 1440 + 360 && e.to <= first + 6) out.push({ e: e, day: e.to - first, a: 0, b: end - 1440 });
                    }
                    for (const s of out) s.side = out.filter(o => o !== s && o.day === s.day && o.a < s.b && o.b > s.a && (o.a < s.a || (o.a === s.a && out.indexOf(o) < out.indexOf(s)))).length;
                    return out;
                }
                // From 8 in the morning to 11 at night, and further when something is planned there.
                readonly property int h0: Math.min(8, ...hours.map(s => Math.floor(s.a / 60)))
                readonly property int h1: Math.max(23, ...hours.map(s => Math.ceil(s.b / 60)))
                readonly property int shown: Math.min(whole.lanes, win.low ? 1 : height > 420 ? 5 : 3)
                readonly property real from: 34 + shown * 20 + (shown ? 2 : 0)
                readonly property real wide: (width - 42 + 2) / 7
                function put(m: real): real { return from + (m / 60 - h0) / (h1 - h0) * (height - from) }
                Repeater {
                    model: Array.from({ length: 8 }, (_, i) => (i + 1) * 3).filter(h => h > week.h0 && h < week.h1)
                    Item { required property int modelData; y: week.put(modelData * 60); width: week.width; Words { y: -8; height: 16; size: 12; color: win.dim2; font.weight: Font.Normal; text: win.clock(parent.modelData * 60) } Rectangle { x: 42; width: parent.width - 42; height: 1; color: win.line } }
                }
                Repeater {
                    model: 7
                    Press {
                        id: col
                        required property int index
                        readonly property int day: week.first + index
                        x: 42 + index * week.wide; width: week.wide - 2; height: week.height
                        activeFocusOnTab: false
                        name: win.full(day)
                        onUsed: win.go(day)
                        onDoubleClicked: mouse => { const h = Math.floor(week.h0 + (mouse.y - week.from) / (week.height - week.from) * (week.h1 - week.h0)); win.type(); if (mouse.y > week.from) { field.text = " at " + win.clock(h * 60); field.input.cursorPosition = 0 } }
                        Chosen { anchors.fill: parent; visible: win.mark === col.day }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 5; spacing: 5
                            Words { visible: col.width > 48; height: 22; size: 12; font.weight: Font.DemiBold; color: win.dim2; text: win.dayNames[Diary.parts(col.day).w].slice(0, 3) }
                            DayNumber { day: col.day }
                        }
                    }
                }
                Repeater {
                    model: week.whole.bits.filter(s => s.lane < week.shown)
                    Strip {
                        required property var modelData
                        x: 42 + modelData.c0 * week.wide + (modelData.begins ? 2 : 0); y: 34 + modelData.lane * 20
                        width: 42 + (modelData.c1 + 1) * week.wide - (modelData.ends ? 4 : 0) - x
                        event: modelData.e; begins: modelData.begins; ends: modelData.ends
                        onUsed: win.open(event, Math.max(event.from, week.first)); onTwice: win.edit()
                    }
                }
                Repeater {
                    model: week.hours
                    Press {
                        id: block
                        required property var modelData
                        readonly property var e: modelData.e
                        readonly property real side: Math.min(modelData.side * 14, week.wide * 0.6)
                        x: 42 + modelData.day * week.wide + 2 + side; y: week.put(modelData.a)
                        width: week.wide - 6 - side; height: Math.max(17, week.put(modelData.b) - y - 2)
                        activeFocusOnTab: false
                        name: e.name + ", " + win.clock(e.at)
                        onUsed: win.open(e, week.first + modelData.day)
                        onDoubleClicked: win.edit()
                        Rectangle {
                            anchors { fill: parent; margins: -1 }
                            radius: 8
                            color: win.dim ? Qt.rgba(0, 0, 0, 0.4) : Qt.rgba(1, 1, 1, 0.85)
                            Rectangle {
                                anchors { fill: parent; margins: 1 }
                                radius: 7
                                color: win.kinds[block.e.kind][1]
                                border { width: win.pick === block.e.key ? 1.5 : 0; color: "white" }
                                Rectangle { width: parent.width; height: parent.height / 2; topLeftRadius: 7; topRightRadius: 7; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.2) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.07) } } }
                            }
                        }
                        Words { x: 6; y: 1; width: parent.width - 10; height: Math.min(18, parent.height - 1); size: 12; font.weight: Font.DemiBold; color: "white"; text: block.e.name }
                        Words { visible: parent.height >= 34; x: 6; y: 17; width: parent.width - 10; height: 16; size: 12; color: "white"; text: win.clock(block.e.at) }
                    }
                }
                Item { // now
                    visible: win.today >= week.first && win.today <= week.first + 6 && Diary.minute >= week.h0 * 60 && Diary.minute <= week.h1 * 60
                    x: 42 + (win.today - week.first) * week.wide; y: week.put(Diary.minute); width: week.wide - 2
                    Rectangle { width: parent.width; height: 2; radius: 1; color: "#e5484d" }
                    Rectangle { x: -3; y: -3; width: 8; height: 8; radius: 4; color: "#e5484d" }
                }
            }
        }

        // ---- Year
        Loader {
            anchors { fill: parent; topMargin: 42 }
            active: win.view === "year"
            sourceComponent: Grid {
                id: year
                readonly property int many: win.thin ? 3 : 4
                readonly property var busy: { const m = {}; for (const e of win.seen(Diary.day(win.here.y, 1, 1), Diary.day(win.here.y, 12, 31))) for (let n = e.from; n <= Math.min(e.to, e.from + 366); n++) if (!m[n]) m[n] = e.kind; return m }
                columns: many; spacing: 8
                Repeater {
                    model: 12
                    Press {
                        id: one
                        required property int index
                        readonly property int first: Diary.day(win.here.y, index + 1, 1)
                        readonly property int lead: first - win.start(first)
                        readonly property int length: Diary.day(win.here.y, index + 2, 1) - first
                        readonly property bool now: win.today >= first && win.today < first + length
                        readonly property real gapX: Math.max(2, Math.min(7, (width - 20 - 49) / 6))
                        readonly property real gapY: Math.max(2, Math.min(5, (height - 34 - 42) / 5))
                        // With room enough the days are numbers instead of dots.
                        readonly property real stepX: Math.min(44, (width - 24) / 7)
                        readonly property real stepY: Math.min(34, (height - 42) / 6)
                        readonly property bool large: stepX >= 22 && stepY >= 20
                        width: (year.width - 8 * (year.many - 1)) / year.many; height: (year.height - 8 * (12 / year.many - 1)) / (12 / year.many)
                        name: win.monthNames[index]
                        onUsed: { win.go(now ? win.today : first); win.view = "month" }
                        Rectangle { anchors.fill: parent; radius: 12; visible: one.lit; color: Qt.rgba(1, 1, 1, win.dim ? 0.08 : 0.34) }
                        Words { x: 12; y: 7; width: parent.width - 16; height: 17; size: 14; font.weight: Font.DemiBold; color: one.now ? (win.dim ? "#7cc4ff" : "#0b62b8") : win.ink; text: win.thin ? one.name.slice(0, 3) : one.name }
                        Repeater {
                            model: one.height > 76 ? one.length : 0
                            Item {
                                id: spot
                                required property int index
                                readonly property int n: one.first + index
                                readonly property string of: year.busy[n] ?? ""
                                readonly property int col: (one.lead + index) % 7
                                readonly property int row: Math.floor((one.lead + index) / 7)
                                x: one.large ? 12 - (one.stepX - 14) / 2 + col * one.stepX : 12 + col * (7 + one.gapX); y: one.large ? 31 + row * one.stepY : 31 + row * (7 + one.gapY)
                                width: one.large ? one.stepX : 7; height: one.large ? one.stepY : 7
                                Rectangle { visible: one.large && spot.n === win.today; anchors.horizontalCenter: parent.horizontalCenter; y: -2; width: 21; height: 21; radius: 10.5; color: "#1d80d6" }
                                Text { visible: one.large; anchors.horizontalCenter: parent.horizontalCenter; height: 17; verticalAlignment: Text.AlignVCenter; text: spot.index + 1; color: spot.n === win.today ? "white" : win.ink; font { family: "Inter Variable"; pixelSize: 12; weight: spot.n === win.today ? Font.DemiBold : Font.Normal; features: ({ tnum: 1 }) } }
                                Bead { visible: one.large && spot.of !== "" && spot.n !== win.today; anchors.horizontalCenter: parent.horizontalCenter; y: Math.min(18, one.stepY - 5); width: 5; of: spot.of }
                                Rectangle { visible: !one.large && spot.n === win.today; anchors { fill: parent; margins: -2 } radius: 6; color: win.dim ? Qt.rgba(124 / 255, 196 / 255, 1, 0.5) : Qt.rgba(47 / 255, 143 / 255, 224 / 255, 0.35) }
                                Rectangle { visible: !one.large && (!spot.of || spot.n === win.today); anchors.fill: parent; radius: 3.5; color: spot.n === win.today ? "#1d80d6" : win.dim ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(20 / 255, 70 / 255, 115 / 255, 0.2) }
                                Bead { visible: !one.large && spot.of !== "" && spot.n !== win.today; width: 7; of: spot.of }
                            }
                        }
                    }
                }
            }
        }
    }
    DropArea { anchors.fill: parent; onDropped: drop => { const f = Mover.paths(drop.urls, drop.getDataAsString("application/x-glos-files")).find(p => /\.ics$/i.test(p)); if (f) { drop.accept(Qt.CopyAction); win.takeIn(f) } } }
    Acts { id: menu; parent: win.contentItem }
    Ask { id: ask; parent: win.contentItem; onAsked: Own.toFront() }
}
