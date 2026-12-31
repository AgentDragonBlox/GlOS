import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Phones: their messages and files here, through the KDE Connect app on the phone.
SetPage {
    id: page
    title: "Phone"
    help: "Your phone and this computer, together."
    readonly property var mine: Phones.all.filter(p => p.paired)
    readonly property var others: Phones.all.filter(p => !p.paired)
    readonly property bool allowed: !Wall.on || Wall.open.some(o => o.port.startsWith("1714-1764"))
    property bool turning: false
    function turn(on: bool): void {
        if (Wall.on && on !== allowed) { turning = true; Wall.change(...(on ? ["open", "1714-1764/any", "Phone link"] : ["close", "1714-1764/any"])); }
        if (!on || allowed) Settings.set("phone", on);
    }
    onAllowedChanged: if (turning) { turning = false; if (allowed) Settings.set("phone", true); }

    // A phone of glass, with its charge in it as water.
    component Phone: Item {
        property var phone
        width: 54; height: 96
        opacity: phone?.near ? 1 : 0.5
        Slab { anchors.fill: parent; radius: 13; high: Tone.well; ring: Qt.vector2d(1, 0.6); lit: Qt.vector3d(1, 0, 0.7); dent: Qt.vector3d(1, 3, 0.22) }
        Item {
            readonly property real part: Math.max(0, phone?.charge ?? 0) / 100
            visible: (phone?.charge ?? -1) >= 0
            x: 3; width: parent.width - 6; height: Math.max(12, (parent.height - 6) * part); y: parent.height - 3 - height
            clip: true
            Behavior on height { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
            Slab { y: parent.height - 90; width: parent.width; height: 90; radius: 10; high: phone?.charge <= 15 ? "#ffb59c" : "#8fe4ff"; base: phone?.charge <= 15 ? "#d9482a" : "#1c86dc" }
            Rectangle { width: parent.width; height: 1.5; color: Qt.rgba(1, 1, 1, 0.8) }
        }
        Rectangle { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 7 } width: 14; height: 4; radius: 2; color: Tone.ink; opacity: 0.35 }
        Glyph { visible: phone?.charging ?? false; anchors.centerIn: parent; size: 24; solid: true; color: "white"; path: "M11.500 5L7 12.600h3.600l-1 6.400 5.600-8.400h-3.600l1-5.600z" }
    }

    SetGroup {
        SetRow { name: "Phone link"; bad: Wall.wrong !== ""; help: Wall.wrong || (Phones.on ? "Its messages and what you copy arrive here, and the other way round." : "Its messages, files and what you copy, here and there."); Flip { name: "Phone link"; on: Phones.on; enabled: !Wall.busy; onUsed: page.turn(!on) } }
    }
    Repeater {
        model: ScriptModel { values: page.mine; objectProp: "id" }
        Rectangle {
            id: card
            required property var modelData
            width: parent.width; height: 128
            radius: 13
            color: Tone.card
            Phone { x: 20; anchors.verticalCenter: parent.verticalCenter; phone: card.modelData }
            Column {
                x: 94; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 16
                spacing: 3
                PageText { width: parent.width; size: 16; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap; text: card.modelData.name }
                PageText { width: parent.width; bottomPadding: 8; faint: true; text: !card.modelData.near ? "Not near, or asleep." : card.modelData.charge < 0 ? "Linked." : card.modelData.charge + "%" + (card.modelData.charging ? ", charging." : ".") }
                Row {
                    spacing: 8
                    PageButton { visible: card.modelData.files; enabled: card.modelData.near && !files.running; name: files.running ? "Opening\u2026" : "Its files"; onUsed: { files.command = ["/usr/lib/glos/glos-phone", "browse", card.modelData.id]; files.running = true; } }
                    PageButton { enabled: card.modelData.near; name: "Let it ring"; onUsed: Phones.act("ring", card.modelData) }
                    PageButton { name: "Unlink"; onUsed: Phones.act("forget", card.modelData) }
                }
            }
        }
    }
    PageText { visible: files.wrong !== ""; x: 14; width: parent.width - 28; color: Tone.wrong; text: files.wrong }
    Process {
        id: files
        property string wrong: ""
        onStarted: wrong = ""
        stdout: SplitParser { onRead: line => { const got = JSON.parse(line); files.wrong = got.failed ?? ""; if (got.path) Quickshell.execDetached(["glos-files", got.path]); } }
    }
    SetGroup {
        visible: Phones.on
        title: page.mine.length ? "Link another" : "Link a phone"
        Repeater {
            model: ScriptModel { values: page.others; objectProp: "id" }
            SetRow {
                id: near
                required property var modelData
                name: modelData.name
                help: modelData.asks ? "It wants to link. Does it show " + modelData.key + " too?" : modelData.asked ? "Accept it on the phone, if it shows " + modelData.key + "." : "Near."
                PageButton { visible: near.modelData.asks || near.modelData.asked; name: "Cancel"; onUsed: Phones.act("cancel", near.modelData) }
                PageButton { visible: !near.modelData.asked; blue: true; name: near.modelData.asks ? "Accept" : "Link"; onUsed: Phones.act(near.modelData.asks ? "accept" : "pair", near.modelData) }
            }
        }
        SetRow { visible: page.others.length === 0; name: "Install KDE Connect on the phone"; help: "It is free, in the app store. Open it while both are on the same network." }
    }
    SetGroup {
        visible: page.mine.length > 0
        SetRow { name: "Send a file"; help: "Right-click it in Files. What the phone sends is in Downloads." }
    }
}
