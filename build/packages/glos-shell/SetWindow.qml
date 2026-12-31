import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Settings: a list of pages on the glass, the chosen page beside it, and a search that understands plain words.
AppWindow {
    id: win

    title: "Settings"
    width: 801; height: 675
    minimumWidth: 480; minimumHeight: 360
    visible: true
    paper: true
    paneLeft: slim ? 57 : 166; paneBottom: 10
    onClosing: Qt.quit()

    readonly property bool slim: width < 600
    property string at: "Appearance"
    property var past: []
    property var next: []
    readonly property string asked: search.text.trim()
    readonly property var found: asked ? [...SetIndex.find(asked), ...Questions.like(asked).map(q => ({ name: q[0], page: "Help/" + q[0], where: "Help", path: Icons.help, tile: "#1c86e0" }))] : []

    property string part: "" // the card of the page to go to
    function go(to: string): void {
        const where = to.split("/")[0], card = to.slice(where.length + 1);
        search.text = "";
        part = card ?? "";
        if (part && where === at) { page.seek(); return; }
        if (where === at || !SetIndex.pages.some(p => p.name === where) && !SetIndex.extra.includes(where)) return;
        past = [...past, at]; next = []; at = where;
    }
    function back(): void {
        if (search.text) { search.text = ""; return; }
        if (!past.length) return;
        const to = past[past.length - 1];
        next = [at, ...next]; past = past.slice(0, -1); at = to;
    }
    function ahead(): void {
        if (!next.length) return;
        const to = next[0];
        past = [...past, at]; next = next.slice(1); at = to;
    }
    Component.onCompleted: { const to = Quickshell.env("GLOS_PAGE") ?? "", page = to.split("/")[0], card = to.slice(page.length + 1); part = card ?? ""; if (page) at = SetIndex.pages.some(p => p.name === page) || SetIndex.extra.includes(page) ? page : at; const app = Quickshell.env("GLOS_UNINSTALL"); if (app) uninstall(app); }
    function uninstall(id: string): void { go("Apps"); Qt.callLater(() => page.item?.ask?.(id)) }
    IpcHandler {
        target: "settings"
        function open(page: string): void { if (page) win.go(page) }
        function uninstall(id: string): void { win.uninstall(id) }
        function find(words: string): string { search.text = words; return win.found.map(f => f.page + "/" + f.name).join(", ") }
    }

    Shortcut { sequences: [StandardKey.Find]; onActivated: search.input.forceActiveFocus() }
    Shortcut { sequences: [StandardKey.Back]; onActivated: win.back() }
    Shortcut { sequences: [StandardKey.Forward]; onActivated: win.ahead() }

    frame: [
        BackButton { x: 12; y: 9; opacity: win.past.length || win.asked ? 1 : 0.72; onUsed: win.back() },
        GlassKey { x: 50; y: 11; visible: !win.slim; name: "Forward"; enabled: win.next.length > 0; thick: 2.2; path: "M5 12h14M13 6l6 6-6 6"; onUsed: win.ahead() },
        Field {
            id: search
            x: win.paneLeft; y: 11
            width: Math.min(262, win.width - x - 126)
            hint: win.slim ? "Find a setting" : "Find a setting, like \u201cbigger text\u201d"
            onAccepted: if (win.found.length) win.go(win.found[0].page)
            onEscaped: text = ""
        },
        Flickable {
            id: rail
            x: 10; y: 52
            width: win.slim ? 38 : 147; height: win.height - y - 54
            contentHeight: places.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: places
                width: rail.width
                spacing: 2
                Repeater {
                    model: SetIndex.pages
                    Item {
                        required property var modelData
                        width: places.width; height: 31 + (modelData.gap ? 9 : 0)
                        RailRow {
                            anchors.bottom: parent.bottom
                            name: parent.modelData.name; path: parent.modelData.path; tile: parent.modelData.tile
                            small: win.slim
                            chosen: win.at === name && !win.asked
                            onUsed: win.go(name)
                        }
                    }
                }
            }
        },
        RailRow {
            x: 10; y: win.height - 48
            width: win.slim ? 38 : 147; height: 38
            name: Machine.person; picture: " " // SetFace below draws it
            small: win.slim
            chosen: win.at === "Accounts" && !win.asked
            onUsed: win.go("Accounts")
            SetFace { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26 }
        }
    ]

    Loader {
        id: page
        anchors.fill: parent
        visible: !win.asked
        source: "Set" + win.at + ".qml"
        focus: true
        function seek(): void { if (win.part) { item?.seek?.(win.part); win.part = ""; } }
        onLoaded: Qt.callLater(seek)
    }
    Connections { target: page.item; ignoreUnknownSignals: true; function onLead(to) { win.go(to) } }

    SetPage {
        visible: win.asked !== ""
        title: win.found.length ? "Settings that match" : "Nothing matches \u201c" + win.asked + "\u201d"
        help: win.found.length ? "Pick one to go to its page." : "Try a shorter word, like \u201csound\u201d or \u201cscreen\u201d."
        Rectangle {
            visible: win.found.length > 0
            width: parent.width; height: hits.height + 10
            radius: 13
            color: Tone.card
            Column {
                id: hits
                x: 5; y: 5
                width: parent.width - 10
                Repeater {
                    model: win.found
                    Press {
                        id: hit
                        required property var modelData
                        name: modelData.name
                        width: hits.width; height: 46
                        onUsed: win.go(modelData.page)
                        Rectangle { anchors.fill: parent; radius: 10; visible: hit.lit; color: Tone.under }
                        Slab {
                            x: 10; anchors.verticalCenter: parent.verticalCenter
                            width: 26; height: 26; radius: 8
                            high: hit.modelData.tile
                            lit: Qt.vector3d(1, 0.6, 0.7); low: Qt.vector4d(5, 7, 5, 0.4)
                            Glyph { anchors.centerIn: parent; size: 15; thick: 2.4; path: hit.modelData.path }
                        }
                        Column {
                            x: 48; anchors.verticalCenter: parent.verticalCenter
                            PageText { strong: true; text: hit.modelData.name }
                            PageText { faint: true; text: hit.modelData.where }
                        }
                    }
                }
            }
        }
    }
}
