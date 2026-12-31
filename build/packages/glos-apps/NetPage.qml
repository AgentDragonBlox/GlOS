import GlOS
import QtQuick

// The network, in Files: folders that other computers share, and the linked phones.
Flickable {
    id: net
    property var win
    signal opened(path: string)
    property var found: [] // computers that answered: { name, address }
    property var inside: null // the one that is open: { name, address, shares }
    property string doing: "" // the address that is being opened
    property string calling: "" // its name
    property string wrong: ""
    property var words: ({}) // by computer: who we are there, for as long as this window is open
    readonly property var kept: Settings.all.netPlaces ?? [] // { name, address }
    readonly property bool searching: finder.busy
    function host(address: string): string { return address.replace(/^\w+:\/\//, "").split("/")[0].replace(/^.*@/, "").toLowerCase() }
    function look(): void { found = []; finder.ask(["/usr/lib/glos/glos-net", "find"]); if (Settings.all.phone ?? false) phones.ask(["/usr/lib/glos/glos-phone", "list"]); }
    onVisibleChanged: if (visible && !finder.busy && !doing) { inside = null; wrong = ""; look(); }

    function open(address: string, name: string, more: var): void {
        doing = address; calling = name; wrong = "";
        opener.ask(["/usr/lib/glos/glos-net", "open", address], Object.assign({}, words[host(address)] ?? {}, more ?? {}));
    }
    // What somebody typed: \\computer\folder, computer/folder or smb://computer/folder
    function typed(text: string): void {
        let to = text.trim().replace(/\\/g, "/");
        if (!to) return;
        if (!/^\w+:\/\//.test(to)) to = "smb://" + to.replace(/^\/+/, "");
        open(to, to.replace(/^\w+:\/\//, ""));
    }
    function answered(user: string, password: string): void {
        const all = Object.assign({}, words); all[host(doing)] = { user: user, password: password };
        words = all;
        open(doing, calling);
    }
    signal wants(name: string, wrong: bool)
    signal doubts(name: string, text: string)

    Asker { id: finder; onSaid: what => net.found = [...net.found, what].sort((a, b) => a.name.localeCompare(b.name)) }
    Asker {
        id: opener
        onSaid: what => {
            const address = net.doing, name = net.calling;
            if (what.ask) { if (what.wrong) { const all = Object.assign({}, net.words); delete all[net.host(address)]; net.words = all; } net.wants(net.inside?.name ?? name, what.wrong); return; }
            if (what.trust) { net.doubts(name, what.trust); return; }
            net.doing = "";
            if (what.failed) net.wrong = "\u201c" + name + "\u201d could not be opened. " + what.failed;
            else if (what.shares) { net.inside = { name: name, address: address, shares: what.shares }; if (!what.shares.length) net.wrong = "\u201c" + name + "\u201d shares nothing."; }
            else {
                const called = net.inside && address.startsWith(net.inside.address.replace(/\/$/, "")) ? name + " on " + net.inside.name : name;
                Settings.set("netPlaces", [{ name: called, address: address, path: what.path }, ...net.kept.filter(k => k.address !== address)].slice(0, 12));
                net.opened(what.path);
            }
        }
        onDone: if (net.doing && !net.busy) {}
    }
    readonly property bool busy: opener.busy
    Asker { id: phones; property var all: []; onSaid: what => {} }
    Asker { id: browser; onSaid: what => { net.doing = ""; if (what.path) net.opened(what.path); else net.wrong = what.failed ?? ""; } }
    function phoneList(): var { try { return JSON.parse(Computer.run(["/usr/lib/glos/glos-phone", "list"]).out).filter(p => p.paired && p.files); } catch (e) { return []; } }
    property var handy: visible && (Settings.all.phone ?? false) ? phoneList() : []

    contentHeight: cards.height + 32
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Column {
        id: cards
        x: 20; y: 16
        width: parent.width - 40
        spacing: 10
        Item {
            width: parent.width; height: 28
            PageText { size: 20; strong: true; text: net.inside ? net.inside.name : "Network"; font.letterSpacing: -0.3 }
            PageButton { anchors.right: parent.right; name: net.inside ? "Back" : net.searching ? "Looking\u2026" : "Look again"; enabled: net.inside !== null || !net.searching; onUsed: { net.wrong = ""; if (net.inside) net.inside = null; else net.look(); } }
        }
        PageText { visible: net.wrong !== ""; width: parent.width; color: Tone.wrong; text: net.wrong }

        component Spot: Press {
            id: spot
            property string path
            property string note
            property bool drops: false // it can be forgotten
            signal gone
            readonly property bool here: net.doing !== "" && net.doing === address
            property string address
            width: cards.width; height: 60
            enabled: !net.busy
            Rectangle { anchors.fill: parent; radius: 13; color: Tone.card }
            Rectangle { anchors.fill: parent; radius: 13; color: Tone.under; visible: spot.lit }
            Glyph { x: 21; anchors.verticalCenter: parent.verticalCenter; size: 28; thick: 1.6; color: Tone.ink; path: spot.path }
            Column {
                x: 72; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 90 - (spot.drops ? 34 : 0)
                PageText { width: parent.width; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap; text: spot.name }
                PageText { visible: text !== ""; width: parent.width; faint: true; elide: Text.ElideRight; wrapMode: Text.NoWrap; text: spot.here ? "Opening\u2026" : spot.note }
            }
            Press {
                visible: spot.drops
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                width: 30; height: 30
                name: "Forget " + spot.name
                onUsed: spot.gone()
                Rectangle { anchors.fill: parent; radius: 15; color: Tone.under; visible: parent.lit }
                Glyph { anchors.centerIn: parent; size: 12; thick: 3; color: Tone.ink; path: Icons.cross }
            }
        }

        Repeater {
            model: net.inside ? net.inside.shares : []
            Spot { required property var modelData; name: modelData.name; address: modelData.address; path: Icons.folder; onUsed: net.open(address, name) }
        }
        Repeater {
            model: net.inside ? [] : net.handy
            Spot {
                required property var modelData
                name: modelData.name; note: modelData.near ? "Phone" + (modelData.charge >= 0 ? ", " + modelData.charge + "% charged" : "") : "Phone, not near"; path: Icons.phone
                address: "phone:" + modelData.id
                enabled: modelData.near && !browser.busy
                onUsed: { net.wrong = ""; net.doing = address; browser.ask(["/usr/lib/glos/glos-phone", "browse", modelData.id]); }
            }
        }
        Repeater {
            model: net.inside ? [] : net.kept
            Spot {
                required property var modelData
                name: modelData.name; note: modelData.address.replace(/^\w+:\/\//, ""); address: modelData.address; path: Icons.folder; drops: true
                onUsed: net.open(address, name)
                onGone: { Settings.set("netPlaces", net.kept.filter(k => k.address !== modelData.address)); if (modelData.path) Computer.start(["/usr/lib/glos/glos-net", "shut", modelData.path]); }
            }
        }
        PageText { visible: !net.inside && net.found.length > 0; x: 4; topPadding: 6; strong: true; text: "Computers here" }
        Repeater {
            model: net.inside ? [] : net.found
            Spot { required property var modelData; name: modelData.name; address: modelData.address; path: Icons.screen; onUsed: net.open(address, name) }
        }
        PageText { visible: !net.inside && !net.searching && net.found.length === 0; x: 4; width: parent.width - 8; faint: true; text: "No computer on this network shares anything. If you know its name, type it below." }
        Row {
            visible: !net.inside
            spacing: 8
            Field { id: way; width: Math.min(320, cards.width - 90); height: 32; onPage: true; path: Icons.net; hint: "Computer or computer/folder"; enabled: !net.busy; onAccepted: net.typed(text) }
            PageButton { height: 32; name: "Open"; enabled: !net.busy && way.text.trim() !== ""; onUsed: net.typed(way.text) }
        }
    }
    ScrollMark { view: net }
}
