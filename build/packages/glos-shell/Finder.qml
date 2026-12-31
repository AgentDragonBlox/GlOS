pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// What search looks through: apps, settings, the person's files, and sums.
Singleton {
    id: finder

    readonly property string home: Quickshell.env("HOME")

    // ---- Files: one quick look through the home folder, kept for a minute.
    property var files: []
    property real looked: 0
    function look(): void { if (!walk.running && Date.now() - looked > 60000) walk.running = true }
    Process {
        id: walk
        // Hidden folders are left out, and it stops after 60,000 names.
        command: ["sh", "-c", "find \"$HOME\" -xdev -mindepth 1 -maxdepth 8 -name '.*' -prune -o -printf '%y\\t%s\\t%T@\\t%P\\n' 2>/dev/null | head -n 60000"]
        stdout: StdioCollector {
            onStreamFinished: {
                finder.files = text.split("\n").filter(l => l).map(l => {
                    const [kind, size, time, ...rest] = l.split("\t"), path = rest.join("\t");
                    const cut = path.lastIndexOf("/");
                    return { folder: kind === "d", size: Number(size), time: Number(time) * 1000, path: path, name: path.slice(cut + 1), low: path.slice(cut + 1).toLowerCase(), where: cut < 0 ? "" : path.slice(0, cut) };
                });
                finder.looked = Date.now();
            }
        }
    }
    readonly property var kinds: ({
        pdf: ["PDF document", "file-pdf"], txt: ["Text file", "file-text"], md: ["Text file", "file-text"], doc: ["Document", "file-text"], docx: ["Document", "file-text"], odt: ["Document", "file-text"],
        png: ["Picture", "file-picture"], jpg: ["Picture", "file-picture"], jpeg: ["Picture", "file-picture"], webp: ["Picture", "file-picture"], svg: ["Picture", "file-picture"], gif: ["Picture", "file-picture"],
        mp3: ["Song", "file-song"], flac: ["Song", "file-song"], ogg: ["Song", "file-song"], wav: ["Sound", "file-song"], m4a: ["Song", "file-song"],
        mp4: ["Video", "file-film"], mkv: ["Video", "file-film"], webm: ["Video", "file-film"], mov: ["Video", "file-film"],
        xls: ["Spreadsheet", "file-sheet"], xlsx: ["Spreadsheet", "file-sheet"], ods: ["Spreadsheet", "file-sheet"], csv: ["Table", "file-sheet"],
        py: ["Python file", "file-code"], js: ["Script", "file-code"], cpp: ["Code", "file-code"], c: ["Code", "file-code"], h: ["Code", "file-code"], qml: ["Code", "file-code"], lua: ["Code", "file-code"], sh: ["Script", "file-code"], html: ["Web page", "file-code"],
        zip: ["Packed file", "file-zip"], gz: ["Packed file", "file-zip"], xz: ["Packed file", "file-zip"], zst: ["Packed file", "file-zip"], "7z": ["Packed file", "file-zip"], rar: ["Packed file", "file-zip"], tar: ["Packed file", "file-zip"]
    })
    readonly property var folders: ({ Music: "folder-music", Pictures: "folder-pictures", Downloads: "folder-downloads", Games: "folder-games", Projects: "folder-blue", Documents: "folder-blue", Videos: "folder-green" })
    function kindOf(name, folder) {
        if (folder) return ["Folder", "pic-" + (folders[name] ?? "folder-yellow")];
        const end = name.includes(".") ? name.split(".").pop().toLowerCase() : "";
        const kind = kinds[end] ?? ["File", "file-other"];
        return [kind[0], "pic-" + kind[1]];
    }
    function sizeOf(n: real): string {
        for (const [unit, most] of [["bytes", 1e3], ["KB", 1e6], ["MB", 1e9]])
            if (n < most) return (most === 1e3 ? n : (n / most * 1e3).toFixed(n / most * 1e3 < 10 ? 1 : 0)) + " " + unit;
        return (n / 1e9).toFixed(1) + " GB";
    }
    function day(time: real): string {
        const days = Math.round((new Date().setHours(0, 0, 0, 0) - new Date(time).setHours(0, 0, 0, 0)) / 86400000);
        return days <= 0 ? "Today" : days === 1 ? "Yesterday" : Qt.formatDate(new Date(time), "d MMM yyyy");
    }
    function fileResult(f) {
        const kind = kindOf(f.name, f.folder), place = f.where ? f.where.split("/").pop() : "Home";
        const facts = f.folder ? [] : [["Size", sizeOf(f.size)]];
        const folder = home + (f.where ? "/" + f.where : "");
        return { group: "Files", name: f.name, note: place, kind: kind[0], image: kind[1], facts: [...facts, ["Changed", day(f.time)], ["Kept in", place]],
            verb: "Open", go: () => Apps.openPath(home + "/" + f.path, f.folder), second: "Show in folder", alt: () => Apps.openPath(folder, true) };
    }

    // ---- Settings that can be changed from here.
    readonly property var settings: {
        const flip = (name, words, tile, path, where, on, go) => ({ group: "Settings", name: name, words: words, note: where, kind: "Setting", tile: tile, path: path, facts: [["Now", on ? "On" : "Off"]], verb: on ? "Turn off" : "Turn on", go: go, stay: true });
        const glass = (id, name, tile) => ({ group: "Settings", name: name + " glass", words: "glass style colour transparent", note: "Appearance", kind: "Setting", tile: tile, path: Icons.drop, facts: [["Now", Look.glass === id ? "In use" : "Not in use"]], verb: "Use this style", go: () => Settings.set("glass", id), stay: true });
        const list = [
            flip("Dark mode", "night black theme light appearance", "#33558f", Icons.moon, "Appearance", Look.night, () => Settings.set("night", !Look.night)),
            flip("Night light", "warm screen blue eyes", "#c96a10", Icons.sun, "Display", Machine.warm, () => Settings.set("nightLight", !Machine.warm)),
            flip("Do not disturb", "quiet notifications silence", "#7a4fd6", Icons.moon, "Notifications", Notices.quiet, () => Settings.set("quiet", !Notices.quiet)),
            flip("Lights as window buttons", "coloured mac close minimise maximise style", "#d6402f", Icons.grid, "Appearance", Desk.lights, () => Settings.set("buttons", Desk.lights ? "glass" : "lights")),
            flip("Hide the taskbar", "auto hides itself bar", "#3d63d8", Icons.down, "Desktop", Desk.hides, () => Settings.set("barHides", !Desk.hides)),
            flip("Tile windows", "tiling snap arrange side automatic", "#7a4fd6", Icons.grid, "Desktop", Machine.tiled, () => Machine.tileWindows(!Machine.tiled)),
            glass("clear", "Clear", "#6f9dbb"), glass("blue", "Blue", "#1767b4"), glass("black", "Black", "#20252d"),
            { group: "Settings", name: "Sound", words: "volume speakers music mute", note: "Control Centre", kind: "Setting", tile: "#d63c6c", path: Icons.vol, facts: [["Now", Machine.muted ? "Muted" : Machine.volume + "%"]], verb: "Change the volume", go: () => Desk.toggle("control"), second: Machine.muted ? "Turn sound on" : "Mute", alt: () => Machine.mute() },
            { group: "Settings", name: "Brightness", words: "screen dim display light", note: "Control Centre", kind: "Setting", tile: "#c96a10", path: Icons.sun, facts: [["Now", Machine.brightness + "%"]], verb: "Change the brightness", go: () => Desk.toggle("control") }
        ];
        if (Machine.radio) list.push(flip("Bluetooth", "headphones wireless", "#3d63d8", Icons.blue, "Devices", Machine.bluetoothOn, () => Machine.flipBluetooth()));
        if (Machine.wifi) list.push(flip("Wi-Fi", "internet network wireless", "#1c86e0", Icons.wifi, "Internet", Machine.wifiOn, () => Machine.flipWifi()));
        return list;
    }
    readonly property var views: [["Open windows", "switch overview all task view", Icons.grid, "flat"], ["Flip 3D", "switch open windows cascade aero", Icons.flip, "flip"]]
        .map(([name, words, path, way]) => ({ group: "Apps", name: name, words: words, note: "View", kind: "View", tile: "#1767b4", path: path, facts: [["Shortcut", "Super + Tab"]], verb: "Open", stay: true, go: () => Desk.showWindows(way) }))
        .concat([["Screenshot", "screen shot picture capture print snip", Icons.picture, "Print", () => Desk.shoot(false)], [Film.on ? "Stop recording" : "Record the screen", "video film capture screen recording recorder stop", Icons.film, "Windows + R", () => Desk.film()], ["Keyboard shortcuts", "keys hotkeys help keyboard shortcut", Icons.keys, "Windows + K", () => Desk.showGuide()]]
            .map(([name, words, path, keys, go]) => ({ group: "Apps", name: name, words: words, note: "", kind: "Part of GlOS", tile: "#1767b4", path: path, facts: [["Shortcut", keys]], verb: "Open", go: () => { Desk.close(); go(); } })))
    readonly property var apps: [...Apps.folders, ...Apps.all].map(a => ({ group: "Apps", name: a.name, words: a.words ?? "", note: "", kind: a.folder ? "Folder of apps" : "App", app: a, facts: a.folder ? [["Apps", String(a.inside.length)]] : [...(a.does ? [["Used for", a.does]] : []), ["Last opened", Apps.lastOpened(a)]], verb: "Open", go: () => Apps.open(a) }))

    // 0 is the best match, 9 is none.
    function rank(name: string, words: string, want: string): int {
        if (name === want) return 0;
        if (name.startsWith(want)) return 1;
        if (name.split(/[ _.-]/).some(w => w.startsWith(want))) return 2;
        if (want.length > 2 && name.includes(want)) return 3;
        if (want.length > 1 && words && words.toLowerCase().split(/\s+/).some(w => w.startsWith(want))) return 4;
        return 9;
    }
    // ---- Sums, worked out by the same code as Calculator. It stays ready while search is open.
    property string asked
    property string settled // the text that the results are for
    property var answer: null
    function ask(text: string): void {
        asked = text;
        // Only a number, or no number at all, is not a sum.
        if (!sums.running || !/\d/.test(text) || /^[\s\d.,%]+$/.test(text)) { answer = null; settled = text; return; }
        late.restart();
        sums.write(text.replace(/[\s=]+$/, "") + "\n");
    }
    Timer { id: late; interval: 80; onTriggered: { finder.answer = null; finder.settled = finder.asked; } }
    Process {
        id: sums
        command: ["/usr/lib/glos/glos-sums"]
        running: Desk.open === "find"
        stdinEnabled: true
        onStarted: finder.ask(finder.asked) // what the start menu handed over
        stdout: SplitParser {
            onRead: line => {
                const got = JSON.parse(line), text = finder.asked;
                if (got.asked !== text.replace(/[\s=]+$/, "")) return;
                late.stop();
                finder.answer = !got.ok || got.empty ? null : { group: "Apps", name: got.value + (got.unit ? " " + got.unit : ""), note: "Answer",
                    kind: got.asked.trim().replace(/\s*[*x\u00d7]\s*(?=[\d(.])/gi, " \u00d7 ").replace(/\s*[/\u00f7]\s*/g, " \u00f7 ").replace(/\s*\+\s*/g, " + ") + " =",
                    app: Apps.named("Calculator"), facts: [], verb: "Copy answer", go: () => { Quickshell.clipboardText = got.value.replace(/,/g, ""); Desk.close(); } };
                finder.settled = text;
            }
        }
    }

    // The best few of each group, and one best of all.
    function find(text) {
        const want = text.trim().toLowerCase();
        if (!want) return [];
        const total = settled === text ? answer : null;
        const hits = [];
        for (const r of [...apps, ...views, ...settings]) {
            // "wifi" means "Wi-Fi" too.
            const name = r.name.toLowerCase();
            const k = Math.min(rank(name, r.words, want), rank(name.replace(/-/g, ""), "", want.replace(/-/g, "")));
            if (k < 9) hits.push([k, r]);
        }
        // Then every other setting, by the same words as in the Settings app. Pages come just before their settings.
        if (want.length > 1)
            if (want.length > 3) for (const q of Questions.like(want)) hits.push([5, { group: "Help", name: q[0], words: "", note: "Help", kind: "Question", tile: "#1c86e0", path: Icons.help, facts: [], verb: "Read", go: () => Apps.settings("Help/" + q[0]) }]);
            for (const [n, s] of SetIndex.find(want).filter(s => s.name !== "Shortcuts" && s[1] !== "Shortcuts").entries()) // those have an entry of their own
                if (!hits.some(h => h[1].name === s.name)) hits.push([Math.min(n ? 4 : 3, rank(s.name.toLowerCase(), "", want)), { group: "Settings", name: s.name, words: "", note: s.whole ? "Settings" : s.where, kind: "Setting", tile: s.tile, path: s.path, facts: [["Page", s.page]], verb: "Open Settings", go: () => Apps.settings(s.page) }]);
        const near = [];
        for (const f of files) {
            const k = rank(f.low, "", want);
            // Same match: what lies nearer comes first, then what is newer.
            if (k < 9) near.push([k, f, f.path.split("/").length]);
        }
        near.sort((a, b) => a[0] - b[0] || a[2] - b[2] || b[1].time - a[1].time);
        for (const [k, f] of near.slice(0, 5)) hits.push([k, fileResult(f)]);
        // Apps before settings before files, when they fit equally well. The sort alone does not keep that order.
        for (const [i, h] of hits.entries()) h[2] = i;
        hits.sort((a, b) => a[0] - b[0] || a[2] - b[2]);
        const found = hits.map(h => h[1]);
        if (total) found.unshift(total);
        if (!found.length) return [];
        const rest = found.slice(1);
        return [{ title: "Best match", rows: [found[0]] }, ...["Apps", "Settings", "Help", "Files"].map(g => ({ title: g, rows: rest.filter(r => r.group === g).slice(0, 2) })).filter(g => g.rows.length)];
    }
}
