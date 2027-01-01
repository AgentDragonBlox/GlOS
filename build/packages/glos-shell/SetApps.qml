import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

SetPage {
    id: page
    title: "Apps"
    help: "Everything installed on this computer."
    property string browser: ""
    property var facts: ({}) // by desktop file: { pack, size, ours }
    property string asking: ""
    property string going: ""
    property string wrong: ""
    // An app that comes or goes while this page is open.
    readonly property int many: Apps.all.length
    onManyChanged: again.restart()
    Timer { id: again; interval: 1500; onTriggered: sizes.running = true }
    property bool getting: false
    property bool missed: false
    // Asked from the desktop: puts the question at the app itself, in sight.
    function ask(id: string): void {
        const app = installed.model.find(a => (a.entry?.id ?? a.ids[0]) === id);
        if (!app || going) return;
        asking = called(app); wrong = "";
        Qt.callLater(seek);
    }
    function seek(): void {
        for (let i = 0; i < installed.count; i++) {
            const row = installed.itemAt(i);
            if (row?.asked) contentY = Math.max(0, Math.min(contentHeight - height, row.mapToItem(contentItem, 0, 0).y - height / 2 + row.height));
        }
    }
    function called(app: var): string { return app.name }
    readonly property var browsers: DesktopEntries.applications.values.filter(e => e.categories.includes("WebBrowser")).map(e => ({ value: e.id, name: e.name }))
    Process { id: which; running: true; command: ["xdg-settings", "get", "default-web-browser"]; stdout: StdioCollector { onStreamFinished: page.browser = text.trim().replace(/\.desktop$/, "") } }
    Process { id: pick; onExited: which.running = true }
    Process {
        id: sizes
        running: true
        // Which package each app came in, how large that is, and whether something else needs it.
        command: ["sh", "-c", 'cd /usr/share/applications && LC_ALL=C pacman -Qo *.desktop 2>/dev/null | awk \'{print $1"\\t"$(NF-1)}\' | sed "s/^.*\\///" > /tmp/glos-apps.$$; cut -f2 /tmp/glos-apps.$$ | sort -u | LC_ALL=C xargs -r pacman -Qi 2>/dev/null | awk -F" : " \'/^Name/{n=$2} /^Required By/{r=$2} /^Installed Size/{print "P\\t"n"\\t"$2"\\t"r}\'; sed "s/^/A\\t/" /tmp/glos-apps.$$; rm -f /tmp/glos-apps.$$; flatpak list --app --columns=application,size 2>/dev/null | sed "s/\\xc2\\xa0/ /g; s/^/F\\t/"; [ ! -x /usr/lib/glos/glos-windows ] || /usr/lib/glos/glos-windows list | sed "s/^/W\\t/"']
        stdout: StdioCollector {
            onStreamFinished: {
                const packs = {}, all = {};
                for (const l of text.split("\n").map(l => l.split("\t"))) {
                    if (l[0] === "P") packs[l[1]] = { size: l[2], needed: l[3].trim().split(/\s+/).some(p => p !== "None" && p !== "glos-games"), // that one is only a list of what games need
                        ours: /\bglos-/.test(l[3]) };
                    else if (l[0] === "A" && packs[l[2]]) all[l[1].replace(/\.desktop$/, "")] = Object.assign({ pack: l[2] }, packs[l[2]]);
                    else if (l[0] === "F" && l[2]) all[l[1]] = { flat: l[1], size: l[2], needed: false, ours: false }; // from the App store
                    else if (l[0] === "W" && l[3]) all[l[1]] = { win: l[2], size: Math.max(1, Math.round(l[3] / 1048576)) + " MB", needed: false, ours: false }; // a Windows app
                }
                page.facts = all;
                const ask = Object.entries(all).filter(([id, f]) => !f.win).map(([id, f]) => id + "=" + (f.flat ? "flat" : f.pack));
                if (ask.length && !count.running) { count.command = ["nice", "/usr/lib/glos/glos-sizes", ...ask]; count.running = true; }
                if (page.asking) Qt.callLater(page.seek);
            }
        }
    }
    // A package knows only what it brought itself. This counts what came later as well: { all, words }
    property var real: ({})
    Process {
        id: count
        stdout: SplitParser {
            onRead: line => {
                const [id, ...much] = line.split("\t"), [app, games, data, cache] = much.map(Number), sum = app + games + data + cache;
                const parts = [["app", app], ["games", games], ["data", data], ["cache", cache]].filter(p => p[1] >= 500000);
                page.real = Object.assign({}, page.real, { [id]: page.bytes(sum) + (parts.length > 1 ? " (" + parts.map(p => p[0] + " " + page.bytes(p[1])).join(", ") + ")" : "") });
            }
        }
    }
    function bytes(n: real): string { const [much, unit] = n >= 1e9 ? [n / 1e9, "GB"] : n >= 1e6 ? [n / 1e6, "MB"] : [n / 1e3, "KB"]; return (much >= 10 || unit === "KB" ? Math.round(much) : much.toFixed(1)) + " " + unit }
    // A Windows app can have more than one entry, and they go together.
    function others(app: var, place: string): string {
        const more = Apps.all.filter(a => a.entry && a.entry.id !== app.entry?.id && facts[a.entry.id]?.win === place).map(a => a.name);
        return more.length ? ", and so do " + more.join(", ") : "";
    }
    function size(text: string): string { let [n, unit] = text.split(" "); if (/^K|^k/.test(unit) && Number(n) >= 1000) { n = (n / 1024).toFixed(1); unit = "MB"; } return (Number(n) >= 10 ? Math.round(n) : n) + " " + unit.replace("i", "").replace("k", "K") }
    Process {
        id: remove
        property string id
        onExited: code => {
            // Its shortcut on the desktop would open nothing now.
            if (code === 0) Quickshell.execDetached(["sh", "-c", '[ ! -f "$1" ] || gio trash -- "$1"', "remove", Quickshell.env("HOME") + "/Desktop/" + id + ".desktop"]);
            if (code !== 0 && code !== 126 && code !== 127) page.wrong = page.going;
            page.going = ""; sizes.running = true;
        }
    }

    SetGroup {
        SetRow { name: "Choose apps"; help: "The ones most people want, and an office app."; PageButton { blue: true; name: "Choose"; onUsed: page.lead("Picks") } }
    }
    SetGroup {
        visible: page.browsers.length > 0
        SetRow {
            name: "Open web pages with"
            PageText { visible: page.browsers.length === 1; faint: true; text: page.browsers[0]?.name ?? "" }
            Choice { visible: page.browsers.length > 1; name: "Open web pages with"; options: page.browsers.slice(0, 3); value: page.browser; onPicked: v => { pick.command = ["xdg-settings", "set", "default-web-browser", v + ".desktop"]; pick.running = true; } }
        }
    }
    Process { id: get; command: ["sh", "-c", 'case $(nmcli -t -f CONNECTIVITY general) in none | limited) exit 3 ;; esac; exec pkexec --disable-internal-agent /usr/lib/glos/glos-admin games']; onExited: code => { page.getting = false; page.missed = ![0, 10, 126, 127].includes(code); sizes.running = true; } }
    SetGroup {
        visible: !Apps.steamHere
        SetRow {
            app: ({ theme: "steam" })
            name: "Steam"
            bad: page.missed
            help: page.missed ? "It could not be fetched. Check the internet and try again." : "For playing games. Not installed."
            PageText { visible: page.getting; faint: true; text: "Getting it\u2026" }
            PageButton { visible: !page.getting; name: "Get"; onUsed: { page.missed = false; page.getting = true; get.running = true; } }
        }
    }
    // ---- What opens by itself after signing in: { file, name, icon, on }
    property var starts: []
    property bool choosing: false
    function entryOf(a: var): string { return a.entry?.id ?? a.ids?.[0] ?? "" } // GlOS knows its own apps without looking them up
    Process {
        id: beginners
        running: true
        command: ["/usr/lib/glos/glos-starts", "list"]
        stdout: StdioCollector { onStreamFinished: page.starts = text.split("\n").filter(l => l).map(l => { const [on, id, icon, name] = l.split("\t"); return { on: on === "on", id: id, icon: icon, name: name }; }) }
    }
    Process { id: begin; onExited: beginners.running = true }
    function start(how: string, id: string): void { begin.command = ["/usr/lib/glos/glos-starts", how, id]; begin.running = true }
    SetGroup {
        title: "Open when you sign in"
        Repeater {
            model: page.starts
            SetRow {
                id: early
                required property var modelData
                app: Apps.all.find(a => page.entryOf(a) + ".desktop" === modelData.id) ?? { theme: modelData.icon }
                name: modelData.name
                Flip { name: early.modelData.name; on: early.modelData.on; onUsed: page.start(on ? "off" : "on", early.modelData.id) }
            }
        }
        SetRow {
            name: page.choosing ? "Which app?" : page.starts.length ? "Another app" : "Nothing opens by itself"
            PageButton { name: page.choosing ? "Cancel" : "Choose"; onUsed: page.choosing = !page.choosing }
        }
        Flow {
            visible: page.choosing
            width: parent.width
            topPadding: 4; bottomPadding: 10
            Repeater {
                model: page.choosing ? Apps.all.filter(a => page.entryOf(a) && page.entryOf(a) !== "glos-installer" && !page.starts.some(s => s.id === page.entryOf(a) + ".desktop")) : []
                Press {
                    id: maybe
                    required property var modelData
                    width: 92; height: 82
                    name: modelData.name
                    onUsed: { page.start("add", page.entryOf(modelData)); page.choosing = false; } // in this order: hiding them removes this button
                    Rectangle { anchors { fill: parent; margins: 2 } radius: 12; color: maybe.lit || maybe.activeFocus ? Tone.under : "transparent" }
                    AppPicture { anchors.horizontalCenter: parent.horizontalCenter; y: 11; size: 36; app: maybe.modelData }
                    PageText { x: 6; y: 52; width: 80; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; text: maybe.name }
                }
            }
        }
    }
    // ---- Where apps go: C, or a volume made in Files
    property var volumes: []
    property string storeAt: "C"
    property string steamAt: "C"
    property var asked: null // { what, name, to } waits for a yes
    property string moving: "" // apps or steam
    property int along: 0
    property string stuck: ""
    function volume(letter: string): string { return (volumes.find(v => v.letter === letter)?.name ?? "") + " (" + letter + ":)" }
    Process {
        id: places
        running: true
        command: ["sh", "-c", "/usr/lib/glos/glos-volumes list; /usr/lib/glos/glos-volumes steam"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const [disk, steam] = text.trim().split("\n"), it = JSON.parse(disk);
                    page.volumes = (it.pieces ?? []).filter(p => p.path); page.storeAt = it.apps ?? "C"; page.steamAt = steam || "C";
                } catch (e) {}
            }
        }
    }
    Process {
        id: carry
        property string last
        stdout: SplitParser { onRead: line => { if (line.startsWith("at ")) page.along = Number(line.slice(3)) } }
        stderr: SplitParser { onRead: line => carry.last = line }
        onStarted: last = ""
        onExited: code => { page.stuck = [0, 126, 127].includes(code) ? "" : last || "This did not work."; page.moving = ""; places.running = true; }
    }
    SetGroup {
        title: "Where apps go"
        SetRow {
            visible: page.volumes.length < 2
            name: "Everything is on GlOS (C:)"
            help: "Make another volume in Files, under This computer, to put apps there."
            PageButton { name: "Open Files"; onUsed: Quickshell.execDetached(["glos-files", "computer:"]) }
        }
        Repeater {
            model: page.volumes.length < 2 ? [] : [{ what: "apps", name: "Apps from the App store" }, { what: "steam", name: "Steam games" }]
            SetRow {
                id: kind
                required property var modelData
                readonly property bool sure: page.asked?.what === modelData.what
                readonly property bool going: page.moving === modelData.what
                readonly property string now: modelData.what === "apps" ? page.storeAt : page.steamAt
                name: sure ? "Move them to " + page.volume(page.asked.to) + "?" : modelData.name
                help: sure ? "The ones you have move there, and new ones go there too." : ""
                PageText { visible: kind.going; faint: true; text: page.along > 0 ? "Moving, " + page.along + "%" : "Moving\u2026" }
                PageButton { visible: kind.sure; name: "Cancel"; onUsed: page.asked = null }
                PageButton {
                    visible: kind.sure; blue: true; name: "Move"
                    onUsed: {
                        const to = page.asked.to;
                        page.asked = null; page.stuck = ""; page.along = 0; page.moving = kind.modelData.what;
                        carry.command = kind.modelData.what === "apps" ? ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "volumes", "apps", to] : ["sh", "-c", "/usr/lib/glos/glos-volumes steam \"$1\" & wait $!", "sh", to]; // both go on when this page is left
                        carry.running = true;
                    }
                }
                Choice {
                    visible: !kind.sure && !kind.going
                    enabled: page.moving === ""
                    name: kind.modelData.name
                    options: page.volumes.slice(0, 5).map(v => ({ value: v.letter, name: v.letter + ":" }))
                    value: kind.now
                    onPicked: to => { if (to !== kind.now) { page.stuck = ""; page.asked = { what: kind.modelData.what, to: to }; } }
                }
            }
        }
        SetRow { visible: page.stuck !== ""; bad: true; name: "They did not move"; help: page.stuck }
    }
    SetGroup {
        title: "Installed"
        Repeater {
            id: installed
            model: Apps.all.filter(a => a.entry || a.theme)
            SetRow {
                id: one
                required property var modelData
                readonly property var fact: page.facts[modelData.entry?.id ?? modelData.ids[0]]
                readonly property string called: page.called(modelData)
                readonly property bool asked: page.asking === called && fact !== undefined && !fact.needed
                app: modelData
                name: asked ? "Uninstall " + called + "?" : called
                bad: page.wrong === called
                help: asked ? (fact.win ? "What it saved in its own place goes too" + page.others(modelData, fact.win) + ". Files in your folders stay." : "Your own files stay.") : bad ? "It could not be uninstalled." : page.real[modelData.entry?.id ?? modelData.ids[0]] ?? (fact ? page.size(fact.size) : "")
                PageText { visible: page.going === one.called; faint: true; text: "Uninstalling\u2026" }
                PageText { visible: one.fact?.needed ?? false; faint: true; text: one.fact?.ours ? "Part of GlOS" : "Needed by other apps" }
                PageButton { visible: one.asked; name: "Keep"; onUsed: page.asking = "" }
                PageButton {
                    visible: one.fact !== undefined && !one.fact.needed && page.going === ""
                    blue: one.asked
                    name: "Uninstall"
                    onUsed: {
                        if (!one.asked) { page.asking = one.called; page.wrong = ""; return; }
                        page.asking = ""; page.going = one.called; remove.id = one.modelData.entry?.id ?? one.modelData.ids[0];
                        // The parts that only this app used go too.
                        remove.command = one.fact.win ? ["/usr/lib/glos/glos-windows", "remove", one.fact.win] : one.fact.flat ? ["sh", "-c", 'flatpak uninstall -y --noninteractive "$1" && { flatpak uninstall -y --noninteractive --unused; true; }', "remove", one.fact.flat] : ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "remove", one.fact.pack];
                        remove.running = true;
                    }
                }
            }
        }
        Repeater {
            model: Apps.ours.filter(a => a.run && a.icon)
            SetRow { required property var modelData; app: modelData; name: modelData.name; PageText { faint: true; text: "Part of GlOS" } }
        }
    }
}
