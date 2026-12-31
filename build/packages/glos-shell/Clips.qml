import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Windows + V: what was copied lately, and emoji. Typing looks through both; Enter or a click puts it into the app behind.
MenuWindow {
    id: menu
    name: "clips"
    readonly property bool faces: Desk.clipFaces // the emoji are shown
    readonly property string asked: find.text.trim().toLowerCase()
    readonly property var clips: [...Copied.all.filter(c => c.pinned), ...Copied.all.filter(c => !c.pinned)].filter(c => !asked || (c.text ?? "picture").toLowerCase().includes(asked))
    property int at: 0 // which one the arrows are on
    property int tone: Settings.all.emojiTone ?? 0 // 0 yellow, 1 to 5 light to dark

    anchors { bottom: true }
    margins.bottom: 51 + Desk.rise
    mask: overBar
    implicitWidth: 498; implicitHeight: 486
    firstFocus: find.input
    onVisibleChanged: if (visible) { find.text = ""; at = 0; list.positionViewAtBeginning(); if (faces && !store.groups.length) store.reload(); firstFocus.forceActiveFocus(); }
    onFacesChanged: { at = 0; find.text = ""; if (faces && !store.groups.length) store.reload(); }
    onAskedChanged: at = 0

    // ---- Emoji
    FileView {
        id: store
        property var groups: [] // { name, all: [[emoji, name, words, tones]] }
        path: menu.faces || groups.length ? Qt.resolvedUrl("emoji.json").toString().replace("file://", "") : ""
        onLoaded: groups = JSON.parse(text())
    }
    property string group: ""
    readonly property var often: Settings.all.emojiOften ?? []
    readonly property string open: group || (often.length >= 16 ? "Often used" : "Smileys") // two rows of them, or the smileys come first
    function toned(e: var): string { return tone && e[3] ? e[3][tone - 1] : e[0]; }
    readonly property var signs: {
        if (!visible || !faces || !store.groups.length) return [];
        if (!asked) return open === "Often used" ? often.map(e => [e, ""]) : store.groups.find(g => g.name === open)?.all ?? [];
        const words = asked.split(/\s+/), fits = (e, w) => { const all = (e[1] + " " + e[2]).split(" "); return e[1].startsWith(w) ? 3 : all.includes(w) ? 2 : all.some(x => x.startsWith(w)) ? 1 : 0; };
        return [].concat(...store.groups.map(g => g.all)).map((e, n) => ({ e, n, by: words.map(w => fits(e, w)) })).filter(x => x.by.every(b => b)).sort((a, b) => b.by.reduce((x, y) => x + y) - a.by.reduce((x, y) => x + y) || a.n - b.n).slice(0, 72).map(x => x.e);
    }
    function write(sign: string): void {
        Settings.set("emojiOften", [sign, ...often.filter(e => e !== sign)].slice(0, 45));
        Desk.close();
        Copied.write(sign);
    }
    function use(): void {
        if (faces) { if (signs[at]) write(toned(signs[at])); }
        else if (clips[at]) { const one = clips[at]; Desk.close(); Copied.paste(one); }
    }
    function step(by: int): void { const n = faces ? signs.length : clips.length; at = Math.max(0, Math.min(n - 1, at + by)); if (faces) grid.positionViewAtIndex(at, GridView.Contain); else list.positionViewAtIndex(at, ListView.Contain); }

    Sheet { x: 39; y: 39; width: 420; height: 408 }
    Item {
        x: 39 + 16; y: 39 + 14
        width: 388; height: 380

        Row {
            id: tabs
            spacing: 6
            Repeater {
                model: [{ name: "Copied", path: Icons.clip, faces: false }, { name: "Emoji", path: Icons.smile, faces: true }]
                Press {
                    id: tab
                    required property var modelData
                    readonly property bool on: menu.faces === modelData.faces
                    name: modelData.name
                    width: label.implicitWidth + 46; height: 32
                    onUsed: { Desk.clipFaces = modelData.faces; find.input.forceActiveFocus(); }
                    Slab { anchors.fill: parent; radius: 16; visible: tab.on || tab.lit; high: Qt.rgba(1, 1, 1, tab.on ? 0.28 : 0.14); lit: Qt.vector3d(1, 0.7, tab.on ? 0.8 : 0.3); ring: Qt.vector2d(0.8, tab.on ? 0.3 : 0.12) }
                    Glyph { x: 12; anchors.verticalCenter: parent.verticalCenter; size: 16; path: tab.modelData.path }
                    Words { id: label; x: 34; height: 32; size: 13.5; weight: Font.DemiBold; text: tab.name }
                }
            }
        }
        Field {
            id: find
            anchors { right: parent.right; left: tabs.right; leftMargin: 12 }
            y: 1
            hint: menu.faces ? "Find an emoji" : "Find something copied"
            onAccepted: menu.use()
            onEscaped: Desk.close()
            input.Keys.onUpPressed: menu.step(menu.faces ? -9 : -1)
            input.Keys.onDownPressed: menu.step(menu.faces ? 9 : 1)
            input.Keys.onLeftPressed: event => { if (menu.faces && !text) menu.step(-1); else event.accepted = false; }
            input.Keys.onRightPressed: event => { if (menu.faces && !text) menu.step(1); else event.accepted = false; }
            input.Keys.onTabPressed: Desk.clipFaces = !menu.faces
            input.Keys.onDeletePressed: event => { if (!menu.faces && !text && menu.clips[menu.at] && !menu.clips[menu.at].pinned) Copied.drop(menu.clips[menu.at]); else event.accepted = false; }
        }

        // ---- Copied
        ListView {
            id: list
            visible: !menu.faces
            y: 44
            width: parent.width; height: parent.height - y
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: menu.visible && !menu.faces ? menu.clips : []; objectProp: "id" }
            delegate: Press {
                id: clip
                required property var modelData
                required property int index
                readonly property bool on: menu.at === index
                readonly property bool picture: modelData.kind === "png"
                name: picture ? "Picture" : modelData.text
                width: list.width; height: picture ? 86 : words.implicitHeight + 22
                activeFocusOnTab: false
                onLitChanged: if (lit) menu.at = index
                onUsed: { menu.at = index; menu.use(); }
                Slab { anchors.fill: parent; radius: 16; high: Qt.rgba(1, 1, 1, clip.on ? 0.26 : 0.10); lit: Qt.vector3d(1, 0.7, clip.on ? 0.8 : 0.4); ring: Qt.vector2d(0.8, clip.on ? 0.32 : 0.16) }
                Image { visible: clip.picture; x: 10; y: 9; width: Math.min(implicitWidth * 68 / Math.max(1, implicitHeight), 300); height: 68; fillMode: Image.PreserveAspectCrop; horizontalAlignment: Image.AlignLeft; asynchronous: true; sourceSize.height: 136; source: clip.picture ? Settings.file(clip.modelData.path) : "" }
                Words { id: words; visible: !clip.picture; x: 14; y: 11; width: parent.width - 28 - (clip.on ? 56 : clip.modelData.pinned ? 24 : 0); height: implicitHeight; size: 13.5; lines: 3; weight: Font.Medium; text: (clip.modelData.text ?? "").replace(/\s*\n\s*/g, "\n") }
                Row {
                    visible: clip.on || clip.modelData.pinned
                    anchors { right: parent.right; rightMargin: 8 } y: 6
                    GlassKey { ink: "white"; width: 26; height: 26; size: 15; name: clip.modelData.pinned ? "Unpin" : "Keep"; path: clip.modelData.pinned && clip.on ? Icons.unpin : Icons.pin; onUsed: Copied.pin(clip.modelData) }
                    GlassKey { ink: "white"; visible: clip.on; width: 26; height: 26; size: 13; name: "Forget"; path: Icons.cross; onUsed: Copied.drop(clip.modelData) }
                }
            }
        }
        ScrollMark { visible: list.visible && share < 0.999; view: list }
        Words { visible: !menu.faces && menu.clips.length === 0; y: 44; width: parent.width; height: parent.height - 44; align: Text.AlignHCenter; size: 14; weight: Font.Medium; lines: 2; text: menu.asked ? "Nothing copied like that" : Copied.keeps ? "What you copy appears here" : "Remembering is off, in Settings, Privacy" }

        // ---- Emoji
        GridView {
            id: grid
            visible: menu.faces
            y: 44
            width: 387; height: parent.height - y - 42
            cellWidth: 43; cellHeight: 43
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: menu.signs
            delegate: Press {
                id: face
                required property var modelData
                required property int index
                name: modelData[1] || modelData[0]
                width: 43; height: 43
                activeFocusOnTab: false
                onLitChanged: if (lit) menu.at = index
                onUsed: menu.write(menu.toned(modelData))
                Slab { anchors { fill: parent; margins: 1 } radius: 13; visible: menu.at === face.index; high: Qt.rgba(1, 1, 1, 0.26); lit: Qt.vector3d(1, 0.7, 0.8); ring: Qt.vector2d(0.8, 0.3) }
                Text { anchors.centerIn: parent; text: menu.toned(face.modelData); font { family: "Noto Color Emoji"; pixelSize: 27 } }
            }
        }
        Words { visible: menu.faces && menu.asked !== "" && menu.signs.length === 0; y: 44; width: parent.width; height: parent.height - 86; align: Text.AlignHCenter; size: 14; weight: Font.Medium; text: "No emoji like that" }
        ScrollMark { visible: grid.visible && share < 0.999; view: grid }
        Row { // the groups, by their first emoji
            visible: menu.faces
            anchors.bottom: parent.bottom
            Repeater {
                model: [...(menu.often.length ? [{ name: "Often used", sign: "" }] : []), ...store.groups.map(g => ({ name: g.name, sign: g.all[0][0] }))]
                Press {
                    id: part
                    required property var modelData
                    readonly property bool on: !menu.asked && menu.open === modelData.name
                    name: modelData.name
                    width: 34; height: 34
                    activeFocusOnTab: false
                    onUsed: { find.text = ""; menu.group = modelData.name; menu.at = 0; grid.positionViewAtBeginning(); }
                    Slab { anchors { fill: parent; margins: 1 } radius: 16; visible: part.on || part.lit; high: Qt.rgba(1, 1, 1, part.on ? 0.28 : 0.14); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.2) }
                    Glyph { visible: !part.modelData.sign; anchors.centerIn: parent; size: 17; path: Icons.past }
                    Text { anchors.centerIn: parent; text: part.modelData.sign; font { family: "Noto Color Emoji"; pixelSize: 18 } }
                }
            }
        }
        Press { // the colour of skin
            visible: menu.faces
            anchors { right: parent.right; bottom: parent.bottom }
            width: 34; height: 34
            name: "Skin colour"
            onUsed: Settings.set("emojiTone", (menu.tone + 1) % 6)
            Text { anchors.centerIn: parent; text: ["\u270b", "\u270b\ud83c\udffb", "\u270b\ud83c\udffc", "\u270b\ud83c\udffd", "\u270b\ud83c\udffe", "\u270b\ud83c\udfff"][menu.tone]; font { family: "Noto Color Emoji"; pixelSize: 19 } }
        }
    }
}
