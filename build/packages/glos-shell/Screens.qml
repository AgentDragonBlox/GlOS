pragma Singleton
import GlOS
import QtQuick
import Quickshell

// The screens of this computer, and what was chosen for each. One is home: it has the taskbar, the icons and the gadgets.
// screen.lua draws them, and goes by the same rules.
Singleton {
    id: screens

    readonly property var all: [...Quickshell.screens].sort((a, b) => a.name < b.name ? -1 : 1)
    readonly property var home: all.find(s => s.name === Settings.all.mainScreen) ?? all.find(s => own(s.name)) ?? all[0] ?? null
    function own(name: string): bool { return /^(eDP|LVDS|DSI)/.test(name) } // the one of the laptop itself
    function named(name: string): var { return all.find(s => s.name === name) ?? null }

    // ---- In the settings each is "name|what it calls itself|mode|size|side of the main screen|how far along it", with ; between.
    readonly property var chosen: (Settings.all.screens ?? "").split(";").filter(s => s).reduce((all, s) => { const [name, says, mode, size, side, shift] = s.split("|"); all[name] = { says: says, mode: mode, size: Number(size) || 0, side: side || "right", shift: Number(shift) || 0 }; return all; }, {})
    function said(m: var): string { return (m.description ?? "").replace(/[^\w .-]/g, "") }
    // m: a screen as Hyprland describes it. Another one on the same plug starts afresh.
    function of(m: var): var { const it = chosen[m.name]; return it && (!it.says || !said(m) || it.says === said(m)) ? it : { says: said(m), mode: "", size: 0, side: "right", shift: 0 } }
    function write(changes: var): void { // by name
        const next = Object.assign({}, chosen, changes);
        Settings.set("screens", Object.entries(next).map(([name, s]) => [name, s.says, s.mode, s.size || "", s.side, Math.round(s.shift)].join("|")).join(";"));
    }
    // Where they lie, from what was chosen: { name: rect }. sizes: how much room each has.
    function lie(main: string, sizes: var): var {
        const m = sizes[main], used = { left: 0, right: 0, above: 0, below: 0 }, out = { [main]: Qt.rect(0, 0, m.w, m.h) };
        for (const name of Object.keys(sizes).sort()) {
            if (name === main) continue;
            const s = sizes[name], across = s.side === "left" || s.side === "right";
            const free = across ? (m.h + s.h) / 2 - 60 : (m.w + s.w) / 2 - 60, shift = Math.max(-free, Math.min(free, s.shift));
            out[name] = across ? Qt.rect(s.side === "left" ? -s.w - used.left : m.w + used.right, (m.h - s.h) / 2 + shift, s.w, s.h)
                : Qt.rect((m.w - s.w) / 2 + shift, s.side === "above" ? -s.h - used.above : m.h + used.below, s.w, s.h);
            used[s.side] += across ? s.w : s.h;
        }
        return out;
    }
}
