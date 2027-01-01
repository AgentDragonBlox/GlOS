import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

SetPage {
    id: page
    title: "Display"
    help: page.several ? "What your screens show, and how large." : "What your screen shows, and how large."
    readonly property int text: Settings.all.textSize ?? 100
    property var screens: [] // as Hyprland describes them, also those that are off
    property string picked: ""
    property var bright: [] // the screens that can show HDR
    readonly property var hdrs: (Settings.all.hdr ?? "").split(";").filter(n => n)
    Process { running: true; command: ["/usr/lib/glos/glos-firmware", "screens"]; stdout: SplitParser { onRead: line => page.bright = JSON.parse(line).hdr } }
    readonly property var screen: screens.find(s => s.name === picked) ?? null // the one the rows below are about
    readonly property bool several: screens.length > 1
    readonly property string main: Screens.home?.name ?? ""
    readonly property string way: Settings.all.screenWay ?? "" // "", "same" or "only NAME"
    readonly property string only: way.startsWith("only ") && screens.some(s => s.name === way.slice(5)) ? way.slice(5) : ""
    readonly property var mine: screen ? Screens.of(screen) : null
    readonly property real size: mine?.size || (Settings.all.screenSize ?? 1)
    property var before: null // what to go back to if the person cannot see the new one
    property int seconds: 0

    function called(m: var): string { return Screens.own(m.name) ? "This laptop" : m.model || m.description || "Screen " + ([...screens].sort((a, b) => (b.name === main) - (a.name === main) || a.name.localeCompare(b.name)).indexOf(m) + 1) }
    function look(): void { monitor.running = true }
    Process {
        id: monitor
        running: true
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.screens = JSON.parse(text).filter(m => m.name !== "FALLBACK").sort((a, b) => a.name < b.name ? -1 : 1); } catch (e) { return; }
                if (page.wants && page.screen && page.dots !== page.wants) { page.cannot = page.wants.replace("x", " \u00d7 "); page.undo(); }
                page.wants = "";
                if (!page.screen) page.picked = (page.screens.find(m => m.focused) ?? page.screens[0])?.name ?? "";
            }
        }
    }
    Connections { target: Screens; function onAllChanged() { later.restart() } } // one was plugged in or out
    // The speeds this screen can do at the size it has now.
    readonly property var speeds: !screen || screen.disabled ? [] : [...new Map(screen.availableModes.map(m => /^(\d+x\d+)@([\d.]+)Hz$/.exec(m)).filter(m => m && m[1] === screen.width + "x" + screen.height).map(m => [Math.round(m[2]), m[1] + "@" + m[2]])).entries()].sort((a, b) => a[0] - b[0])
    // How many dots it shows: { name, note, value: the mode }. Laptops often name only their own size. The graphics card then draws
    // a smaller picture of the same shape and enlarges it, so those are offered as well (Hyprland makes the mode).
    readonly property var sizes: {
        if (!screen || screen.disabled) return [];
        const all = new Map();
        for (const m of screen.availableModes) {
            const [, w, h, hz] = /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(m) ?? [];
            if (!w || w < 1024 || h < 600) continue;
            const was = all.get(w + "x" + h);
            if (!was || Number(hz) > Number(was.hz)) all.set(w + "x" + h, { w: Number(w), h: Number(h), hz: hz });
        }
        const best = [...all.values()][0]; // the one it was made for is named first
        if (!best) return [];
        if (all.size < 4) {
            const shape = best.w / best.h, near = r => Math.abs(shape - r) < 0.02;
            const more = near(1.6) ? [[2560, 1600], [1920, 1200], [1680, 1050], [1440, 900], [1280, 800]] : near(16 / 9) ? [[2560, 1440], [1920, 1080], [1600, 900], [1280, 720]]
                : [0.85, 0.75, 0.66].map(part => [Math.round(best.w * part / 8) * 8, Math.round(best.h * part / 2) * 2]);
            for (const [w, h] of more) if (w < best.w && w >= 1024 && !all.has(w + "x" + h)) all.set(w + "x" + h, { w: w, h: h, hz: best.hz });
        }
        return [...all.values()].sort((a, b) => b.w * b.h - a.w * a.h).map(s => ({ name: s.w + " \u00d7 " + s.h, note: s === best ? "Made for this screen" : "", value: s.w + "x" + s.h + "@" + s.hz }));
    }
    readonly property string dots: screen ? screen.width + "x" + screen.height : ""
    property string wants: "" // the size that was just asked for
    property string cannot: "" // one that this screen did not take
    // Does something to the screens, and asks whether it may stay.
    function risk(does: var): void {
        if (!before) before = [Settings.all.mainScreen ?? "", way, Settings.all.screens ?? ""];
        Settings.set("screenTry", [Math.round(Date.now() / 1000) + 18, ...before].join("~")); // the desktop takes it back if this window cannot
        does();
        seconds = 15;
        contentY = 0; // the question stands at the top
        later.restart();
    }
    function change(what: var): void { const next = Object.assign({}, mine, what); risk(() => Screens.write({ [screen.name]: next })) }
    function keep(): void { before = null; seconds = 0; Settings.set("screenTry", "") }
    function undo(): void { if (!before) return; ["mainScreen", "screenWay", "screens"].forEach((k, i) => Settings.set(k, before[i])); keep(); later.restart(); }
    // The one that had the taskbar now stands on the other side of the new one.
    function hoist(name: string): void {
        const it = Screens.of(screens.find(s => s.name === name)), old = screens.find(s => s.name === main);
        if (old) Screens.write({ [old.name]: Object.assign({}, Screens.of(old), { side: { left: "right", right: "left", above: "below", below: "above" }[it.side], shift: -it.shift }) });
        Settings.set("mainScreen", name);
    }
    Timer { interval: 1000; repeat: true; running: page.before !== null; onTriggered: if (--page.seconds <= 0) page.undo() }
    Timer { id: later; interval: 900; onTriggered: page.look() }
    Component.onDestruction: undo()

    SetGroup {
        visible: page.before !== null
        SetRow { name: "Keep this?"; help: "It goes back by itself in " + page.seconds + (page.seconds === 1 ? " second." : " seconds."); PageButton { name: "Go back"; onUsed: page.undo() } PageButton { blue: true; name: "Keep"; onUsed: page.keep() } }
    }
    ScreenMap {
        visible: page.several
        main: page.main
        picked: page.picked
        screens: page.screens.map(m => { const it = Screens.of(m), turned = m.transform % 2 === 1, w = m.width / (m.scale || 1), h = m.height / (m.scale || 1);
            return { name: m.name, title: page.called(m), w: (turned ? h : w) || 1440, h: (turned ? w : h) || 810, side: it.side, shift: it.shift, on: !m.disabled }; })
        onChosen: name => { page.picked = name; if (page.only && page.only !== name) page.risk(() => Settings.set("screenWay", "only " + name)); }
        onMoved: (name, side, shift) => Screens.write({ [name]: Object.assign({}, Screens.of(page.screens.find(s => s.name === name)), { side: side, shift: shift }) })
    }
    SetGroup {
        visible: page.several
        SetRow {
            name: "Use the screens"
            help: page.only ? "Click the one you want to use." : page.way === "same" ? "Both show the same." : "Drag them to where they stand."
            Choice { name: "Use the screens"; options: [{ value: "", name: "Side by side" }, { value: "same", name: "Same picture" }, { value: "only", name: "Only one" }]; value: page.only ? "only" : page.way === "same" ? "same" : ""
                onPicked: v => { const next = v === "only" ? "only " + page.picked : v; if (next !== page.way) page.risk(() => Settings.set("screenWay", next)) } }
        }
        SetRow { visible: !page.only && page.way !== "same"; name: "Taskbar and desktop icons"; help: page.picked === page.main ? "" : "They live on one screen. The taskbar visits the others."; PageText { visible: page.picked === page.main; faint: true; text: "On this screen" } PageButton { visible: page.picked !== page.main; name: "Move here"; onUsed: page.hoist(page.picked) } }
    }
    Rectangle {
        visible: !page.several
        width: parent.width; height: Math.max(92, sample.height + 24)
        radius: 13
        color: Tone.card
        Image { x: 18; anchors.verticalCenter: parent.verticalCenter; width: 77; height: 72; source: "icons/set-screen.png"; sourceSize: Qt.size(160, 150) }
        Column {
            id: sample
            x: 113; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 18
            PageText { width: parent.width; strong: true; text: "Text looks like this" }
            PageText { width: parent.width; text: "In Settings, web pages and most apps." }
        }
    }
    SetGroup {
        SetRow { name: "Text size"; Range { name: "Text size"; width: page.width < 440 ? 150 : 262; value: (page.text - 80) / 0.7; now: page.text + "%"; step: 5 / 0.7; onMoved: v => Settings.set("textSize", Math.round((80 + v * 0.7) / 5) * 5) } }
        SetRow { name: "Size of everything"; help: page.several && page.screen ? "On \u201c" + page.called(page.screen) + "\u201d." : "Text, buttons and pictures together."; Choice { name: "Size of everything"; options: [{ value: 0.75, name: "Small" }, { value: 1, name: "Normal" }, { value: 1.125, name: "Large" }]; value: page.size; onPicked: v => { if (v !== page.size) page.change({ size: v }) } } }
    }
    SetGroup {
        visible: page.sizes.length > 1
        SetRow {
            name: "Resolution"
            help: page.cannot ? "This screen cannot show " + page.cannot + "." : page.several && page.screen ? "On \u201c" + page.called(page.screen) + "\u201d." : "Lower is less sharp, but faster in games."
            bad: page.cannot !== ""
            PageButton { name: page.dots.replace("x", " \u00d7 "); onUsed: chooser.open = true }
        }
    }
    SetGroup {
        SetRow { name: "Brightness"; Range { name: "Brightness"; width: page.width < 440 ? 150 : 262; value: Machine.brightness; now: Machine.brightness + "%"; onMoved: v => Machine.setBrightness(v) } }
        SetRow { name: "Night light"; help: "Warmer colours, easier on your eyes."; Flip { name: "Night light"; on: Machine.warm; onUsed: Settings.set("nightLight", !on) } }
    }
    SetGroup {
        visible: Fold.touch
        SetRow { name: "Turn the picture"; help: Fold.turn !== "auto" ? "It stays like this." : "It follows how you hold the computer."; Choice { name: "Turn the picture"; options: [{ value: "auto", name: "By itself" }, { value: "0", name: "Wide" }, { value: "1", name: "Upright" }]; value: Fold.turn === "2" ? "0" : Fold.turn === "3" ? "1" : Fold.turn; onPicked: v => Settings.set("turn", v === "1" && Fold.way === 3 ? "3" : v === "0" && Fold.way === 2 ? "2" : v) } }
    }
    SetGroup {
        visible: page.screen !== null && page.bright.includes(page.picked)
        SetRow {
            name: "HDR"; help: "Brighter lights and more colours in films and games that have it."
            Flip { name: "HDR"; on: page.hdrs.includes(page.picked); onUsed: Settings.set("hdr", (on ? page.hdrs.filter(n => n !== page.picked) : [...page.hdrs, page.picked]).join(";")) }
        }
    }
    SetGroup {
        visible: page.speeds.length > 1
        SetRow { name: "Smoothness"; help: page.several && page.screen ? "On \u201c" + page.called(page.screen) + "\u201d." : "A lower number saves battery."; Choice { name: "Smoothness"; options: page.speeds.slice(-4).map(s => ({ value: s[0], name: s[0] + " Hz" })); value: Math.round(page.screen?.refreshRate ?? 0); onPicked: v => page.change({ mode: page.speeds.find(s => s[0] === v)[1] }) } }
    }
    SetChooser {
        id: chooser
        page: page; title: "Resolution"
        rows: page.sizes
        value: page.sizes.find(s => s.value.startsWith(page.dots + "@"))?.value
        onPicked: value => { page.cannot = ""; if (value.startsWith(page.dots + "@")) return; page.change({ mode: value }); page.wants = value.split("@")[0]; }
    }
}
