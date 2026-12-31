pragma Singleton
import GlOS
import QtQuick
import Quickshell

// Which gadgets and app folders lie on the desktop, where, and how large. A new desktop has none.
// A place is that of the gadget's surface, from the right and top of the screen. All of them are multiples of 3,
// so the surfaces end on whole screen dots at 4/3 scale.
Singleton {
    id: shelf

    // room: what the surface has around the glass for its shadow: top, right, bottom, left. glass.lua knows it too.
    // foot: what stands below the glass, such as the name of a folder.
    readonly property var kinds: [...own, ...Apps.folders.map(f => ({ kind: "folder-" + f.folder, folder: f, name: f.name, path: Icons.grid, wide: 154, high: 154, round: 30, room: [28, 24, 52, 26], foot: 24, right: 0, top: 0 }))]
    readonly property var own: [
        { kind: "clock", name: "Clock", path: Icons.past, wide: 154, high: 154, round: 77, room: [28, 29, 28, 27], right: 165, top: 0 },
        { kind: "digital", name: "Digital clock", path: Icons.figures, wide: 324, high: 110, round: 28, room: [27, 24, 28, 27], right: 0, top: 0 },
        { kind: "weather", name: "Weather", path: Icons.sun, wide: 154, high: 154, round: 30, room: [28, 24, 28, 26], right: 0, top: 0 },
        { kind: "calendar", name: "Calendar", path: Icons.dates, wide: 324, high: 218, round: 30, room: [27, 24, 28, 27], right: 0, top: 171 },
        { kind: "music", name: "Music", path: Icons.music, wide: 324, high: 92, round: 28, room: [27, 24, 28, 27], right: 0, top: 405 }
    ]
    readonly property var sizes: [{ name: "Small", size: 0.8 }, { name: "Medium", size: 1 }, { name: "Large", size: 1.4 }]
    readonly property real least: 0.7
    readonly property real most: 2.2
    readonly property int gap: 16
    readonly property int wide: Quickshell.screens[0]?.width ?? 1440
    readonly property int high: Quickshell.screens[0]?.height ?? 810

    readonly property var list: (Settings.all.gadgetList ?? []).filter(g => kinds.some(k => k.kind === g.kind))
    property var moving: null // the one the mouse is moving or pulling larger, as it is now
    property string over: "" // the one under the pointer
    property string part: "" // and the part of it: close, corner or move
    property point pointer // on it, measured in its glass at its own size
    signal pressed(string kind, point at)
    signal rolled(string kind, int steps)

    function about(kind: string): var { return kinds.find(k => k.kind === kind) }
    function has(kind: string): bool { return list.some(g => g.kind === kind) }
    // What it is right now, with its glass measured on the screen; null when it is not on the desktop.
    function now(kind: string): var {
        const g = moving?.kind === kind ? moving : list.find(g => g.kind === kind);
        return g ? laid(kind, g.right, g.top, g.size) : null;
    }
    function thirds(n: real): int { return Math.round(n / 3) * 3 }
    function fits(kind: string, size: real): real {
        const k = about(kind), [t, r, b, l] = k.room;
        return Math.max(least, Math.min(size, most, (wide - 48) / k.wide, (high - 120) / k.high));
    }
    function laid(kind: string, right: real, top: real, size: real): var {
        const k = about(kind), [t, r, b, l] = k.room, s = fits(kind, size);
        const w = thirds(k.wide * s + l + r), h = thirds(k.high * s + t + b);
        // Always whole on the screen, and above the bars.
        const x = Math.max(thirds(18 - r), Math.min(thirds(right), thirds(wide - w + l - 18))), y = Math.max(thirds(18 - t), Math.min(thirds(top), thirds(high - 84 - h + b - (k.foot ?? 0))));
        const glass = Qt.rect(wide - x - w + l, y + t, w - l - r, h - t - b);
        // left: it hangs on that side of the screen, and is pulled larger from its right corner.
        return { kind: kind, right: x, top: y, size: s, width: w, height: h, glass: glass, foot: k.foot ?? 0, left: glass.x + glass.width / 2 < wide / 2 };
    }
    function others(kind: string): var { return list.filter(o => o.kind !== kind).map(o => now(o.kind)) }
    // Close to a neighbour's edge, or to the side of the screen, it lines up with that.
    function lined(g: var, others: var): var {
        const a = g.glass, edges = side => [].concat(...others.map(o => side(o.glass, o.foot)));
        const near = (from, to) => to.reduce((best, n) => Math.abs(n - from) < Math.abs(best) ? n - from : best, 9);
        const step = (low, high) => { const d = Math.abs(low) <= Math.abs(high) ? low : high; return Math.abs(d) < 9 ? d : 0; };
        const dx = step(near(a.x, [24, ...edges(o => [o.x, o.x + o.width + gap])]), near(a.x + a.width, [wide - 24, ...edges(o => [o.x + o.width, o.x - gap])]));
        const dy = step(near(a.y, [28, ...edges((o, foot) => [o.y, o.y + o.height + foot + gap])]), near(a.y + a.height, edges(o => [o.y + o.height, o.y - gap - g.foot])));
        return laid(g.kind, g.right - dx, g.top + dy, g.size);
    }
    function free(g: var, others: var): bool {
        const a = g.glass, n = gap - 2; // with some air between them
        return !others.some(o => {
            const b = o.glass;
            return a.x < b.x + b.width + n && b.x < a.x + a.width + n && a.y < b.y + b.height + o.foot + n && b.y < a.y + a.height + g.foot + n;
        });
    }
    // The free place closest to where it is. On a full desktop it stays.
    function nearest(g: var, others: var): var {
        if (free(g, others)) return g;
        for (let far = 6; far < wide; far += 6)
            for (let turn = 0; turn < 16; turn++) {
                const next = laid(g.kind, g.right + far * Math.cos(turn * Math.PI / 8), g.top + far * Math.sin(turn * Math.PI / 8), g.size);
                if (!free(next, others)) continue;
                const neat = lined(next, others);
                return free(neat, others) ? neat : next;
            }
        return g;
    }
    property var gliding: [] // those that move aside by themselves
    Timer { id: rest; interval: 320; onTriggered: shelf.gliding = [] }
    // Puts one down. Dropped on another it goes beside it; one that grew stays, and the others make room.
    function put(g: var, stays: bool): void {
        const all = others(g.kind), at = stays ? g : nearest(g, all), moved = at === g ? [] : [g.kind], placed = [at];
        for (let i = 0; i < all.length; i++) {
            const o = all[i], next = stays && !free(o, [at]) ? nearest(o, [...placed, ...all.slice(i + 1)]) : o;
            if (next !== o) moved.push(o.kind);
            placed.push(next);
        }
        gliding = moved;
        rest.restart();
        Settings.set("gadgetList", placed.map(o => ({ kind: o.kind, right: o.right, top: o.top, size: o.size })));
    }
    function remove(kind: string): void { Settings.set("gadgetList", list.filter(g => g.kind !== kind)) }
    // Where the person clicked, or at its own place at the top right.
    function add(kind: string, at: var): void {
        const k = about(kind);
        if (has(kind)) return;
        put(at ? lined(laid(kind, wide - at.x - k.wide - k.room[1], at.y - k.room[0], 1), others(kind)) : laid(kind, k.right, k.top, 1), false);
        gliding = [];
    }
    function pulled(g: var, size: real): var {
        const next = laid(g.kind, g.right, g.top, size);
        return Object.assign(laid(g.kind, g.left ? g.right + g.width - next.width : g.right, g.top, size), { left: g.left });
    }
    // Another size, with the side towards the middle of the screen moving.
    function resize(kind: string, size: real): void {
        put(pulled(now(kind), size), true);
    }
}
