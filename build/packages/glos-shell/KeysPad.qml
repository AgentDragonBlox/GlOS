import GlOS
import QtQuick

// The keys of the keyboard on the screen, with the letters where they are on the person's own keyboard.
// It only says what was pressed. A finger works a key when it lands, so two thumbs can type quickly.
Item {
    id: pad

    property var letters: [] // rows of { low, high }
    property bool numbers: false // it opens with the numbers
    property bool plain: false // for a password only: no Ctrl, arrows and so on
    signal wrote(string character, bool ctrl, bool alt)
    signal pressed(int key, bool shift, bool ctrl, bool alt)
    property bool shown: visible // its window too, for what is only needed then
    signal away

    property string page: "abc" // or "123" or "more"
    property int shift: 0 // 1 for the next letter, 2 until it is pressed again
    property bool ctrl: false
    property bool alt: false
    property double shifted: 0
    readonly property bool touched: Object.keys(lit).length > 0
    onNumbersChanged: page = numbers ? "123" : "abc"
    // A finger that was down when the keyboard went away never tells that it left: it is dropped here with the area, or the next first key would be lost.
    function fresh(): void { fingers.active = false; fingers.active = true; page = numbers ? "123" : "abc"; shift = 0; ctrl = alt = false; lit = {}; again.stop() }

    property real grow: 1 // larger on a large touchscreen
    readonly property real gap: 7 * Math.min(grow, 1.3)
    readonly property real tall: Math.round(54 * grow)
    implicitHeight: rows.length * (tall + gap) - gap

    function sign(text) { return [...text].map(c => ({ say: c })) }
    readonly property var lowest: [
        page === "abc" ? { say: "?123", go: "123", wide: 1.5, dim: true } : { say: "ABC", go: "abc", wide: 1.5, dim: true },
        ...(plain ? [] : page === "abc" ? [{ say: "Ctrl", hold: "ctrl", wide: 1.2, dim: true }] : [{ say: "Esc", key: 1, wide: 1.1, dim: true }, { say: "Tab", key: 15, wide: 1.1, dim: true }, { say: "Alt", hold: "alt", wide: 1.1, dim: true }]),
        { say: " ", name: "Space", key: 57, wide: 4.4 },
        ...(plain ? [] : [{ path: Icons.back, name: "Left", key: 105, dim: true, repeat: true }, ...(page === "abc" ? [] : [{ path: "M6 14l6-6 6 6", name: "Up", key: 103, dim: true, repeat: true }, { path: Icons.down, name: "Down", key: 108, dim: true, repeat: true }]), { path: Icons.next, name: "Right", key: 106, dim: true, repeat: true }]),
        { path: "M3 4h18v10H3zM7 11h10M7 7.500h.01M12 7.500h.01M17 7.500h.01M9 18l3 3 3-3", name: "Put the keyboard away", hide: true, wide: 1.2, dim: true }
    ]
    readonly property var rub: ({ path: Icons.wipe, name: "Rub out", key: 14, wide: 1.5, dim: true, repeat: true })
    readonly property var enter: ({ path: "M20 6v7H5M9 9l-4 4 4 4", name: "Enter", key: 28, wide: 1.6, blue: true })
    readonly property var up: ({ path: shift === 2 ? "M12 3l8 8h-4v6H8v-6H4zM8 21h8" : "M12 4l8 8.500h-4V20H8v-7.500H4z", name: "Shift", go: "shift", wide: 1.4, dim: true })
    readonly property var rows: {
        if (page === "123") return [[...sign("1234567890"), rub], [...sign("@#₹&*()'\""), enter], [{ say: "= \\ <", go: "more", wide: 1.5, dim: true }, ...sign("%-+/;:!?")], lowest];
        if (page === "more") return [[...sign("~`|•°§{}[]"), rub], [...sign("$€£¥^_=\\…"), enter], [{ say: "?123", go: "123", wide: 1.5, dim: true }, ...sign("<>«»–—,.")], lowest];
        const n = letters.length, own = r => (letters[r] ?? []).map(k => ({ say: shift ? k.high : k.low }));
        const top = n > 3 ? [own(0)] : [];
        return [...top, [...own(n - 3), rub], [...(letters[n - 2]?.length < letters[n - 3]?.length ? [{ none: true, wide: 0.45 }] : []), ...own(n - 2), enter], [up, ...own(n - 1), ...[[",", "!"], [".", "?"]].filter(k => !letters.some(row => row.some(l => l.low === k[0]))).map(k => ({ say: shift ? k[1] : k[0] })), up], lowest];
    }
    // Every key with its place. Keys that say one letter are equally wide in all rows; the others take what is left.
    readonly property var keys: {
        const wide = k => k.wide ?? 1;
        const most = Math.max(...rows.slice(0, -1).map(r => r.reduce((a, k) => a + wide(k), 0)));
        const one = (width + gap) / most, all = [];
        rows.forEach((row, r) => {
            const free = row.filter(k => k.wide && !k.none), rest = most - row.reduce((a, k) => a + (k.none ? k.wide : k.wide ? 0 : 1), 0), sum = free.reduce((a, k) => a + k.wide, 0);
            let x = free.length ? 0 : (most - row.length) / 2 * one;
            row.forEach(k => {
                const w = (k.none ? k.wide : k.wide ? k.wide / sum * rest : 1) * one;
                if (!k.none) all.push(Object.assign({ x: x, y: r * (tall + gap), width: w - gap, height: tall, id: r + ":" + (k.name ?? k.go ?? k.hold ?? k.say) + ":" + Math.round(x) }, k));
                x += w;
            });
        });
        return all;
    }
    function at(x: real, y: real): var { // the closest one, so the gaps are not dead
        let best = null, least = 40;
        for (const k of keys) {
            const far = Math.max(k.x - x, x - k.x - k.width, 0) + Math.max(k.y - y, y - k.y - k.height, 0);
            if (far < least) { least = far; best = k; }
        }
        return best;
    }
    function use(k: var): void {
        const c = ctrl, a = alt, s = shift > 0;
        if (k.hide) { away(); return; }
        if (k.hold) { if (k.hold === "ctrl") ctrl = !ctrl; else alt = !alt; return; }
        if (k.go === "shift") {
            const quick = Date.now() - shifted < 350;
            shifted = Date.now();
            shift = shift === 1 && quick ? 2 : shift ? 0 : 1;
            return;
        }
        if (k.go) { page = k.go; return; }
        if (k.key) pressed(k.key, s && k.key !== 57, c, a); else wrote(k.say, c, a);
        ctrl = alt = false;
        if (shift === 1) shift = 0;
    }

    property var lit: ({}) // finger -> the key under it
    property var held: null
    Timer { id: again; onTriggered: { if (pad.held) { pad.use(pad.held); interval = 45; restart(); } } }
    onVisibleChanged: { lit = {}; again.stop() }

    Loader { id: click; active: pad.shown && Sounds.on && !Sounds.off.includes("key"); source: "KeysClick.qml" }
    Loader {
        id: fingers
        anchors { fill: parent; margins: -10 }
        sourceComponent: MultiPointTouchArea {
            mouseEnabled: true
            maximumTouchPoints: 5
            function letGo(points): void {
                const now = Object.assign({}, pad.lit);
                for (const p of points) delete now[p.pointId];
                pad.lit = now;
                again.stop();
            }
            onPressed: points => {
                const now = Object.assign({}, pad.lit);
                for (const p of points) {
                    const k = pad.at(p.x - 10, p.y - 10);
                    if (!k) continue;
                    now[p.pointId] = k.id;
                    pad.held = k.repeat ? k : null;
                    if (k.repeat) { again.interval = 420; again.restart(); } else again.stop();
                    pad.lit = Object.assign({}, now);
                    click.item?.play(k); // not for each letter that a held key takes away
                    pad.use(k);
                }
            }
            onReleased: points => letGo(points)
            onCanceled: points => letGo(points)
        }
    }

    Repeater {
        model: pad.keys.length
        Item {
            id: key
            required property int index
            readonly property var it: pad.keys[index] ?? { id: "", x: 0, y: 0, width: 0, height: 0 }
            readonly property bool down: Object.values(pad.lit).includes(it.id)
            readonly property bool set: (it.go === "shift" && pad.shift > 0) || (it.hold === "ctrl" && pad.ctrl) || (it.hold === "alt" && pad.alt)
            x: it.x; y: it.y; width: it.width; height: it.height
            Accessible.role: Accessible.Button
            Accessible.name: it.name ?? it.say ?? ""
            Slab {
                anchors.fill: parent
                radius: 13 * Math.min(pad.grow, 1.4)
                glossy: key.it.blue === true
                high: key.it.blue ? (key.down ? "#1470c4" : "#2f8fe0") : key.set ? Qt.rgba(1, 1, 1, 0.82) : Qt.rgba(1, 1, 1, key.down ? 0.42 : key.it.dim ? 0.10 : 0.20)
                upper: key.it.blue ? "#1470c4" : high; lower: key.it.blue ? (key.down ? "#084f94" : "#0a5fb0") : high; base: key.it.blue ? "#1c80d2" : high
                lit: Qt.vector3d(1, 0.7, key.it.dim ? 0.24 : 0.42)
                ring: Qt.vector2d(0.8, 0.10)
                drop: Qt.vector3d(1, 4, 0.16)
            }
            Shaded {
                anchors.fill: parent
                strength: key.set ? 0 : 0.62
                Text {
                    visible: key.it.path === undefined
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: key.it.say ?? ""
                    textFormat: Text.PlainText
                    color: key.set ? "#04203a" : "white"
                    font { family: "Inter Variable"; pointSize: (key.it.wide ? 11.25 : 16) * Math.min(pad.grow, 1.5); weight: key.it.wide ? Font.DemiBold : Font.Medium }
                }
                Glyph { visible: key.it.path !== undefined; anchors.centerIn: parent; size: Math.round(22 * Math.min(pad.grow, 1.5)); thick: 2; color: key.set ? "#04203a" : "white"; path: key.it.path ?? "" }
            }
        }
    }
}
