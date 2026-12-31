import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Questions people have, with a short answer and a button that goes there.
SetPage {
    id: page
    title: "Help"
    help: "Pick a question, or type one at the top."
    property string open: ""
    function toggle(ask: string): void { open = open === ask ? "" : ask }
    // Asked from the search: opens one question, in sight.
    function seek(ask: string): void {
        open = ask;
        Qt.callLater(() => { for (let i = 0; i < parts.count; i++) { const at = parts.itemAt(i)?.place(ask) ?? -1; if (at >= 0) contentY = Math.max(0, Math.min(contentHeight - height, at - 80)); } });
    }
    function go(where: string): void {
        const cut = where.indexOf(":"), kind = cut < 0 ? where : where.slice(0, cut), rest = where.slice(cut + 1), desk = (...words) => Quickshell.execDetached(["qs", "-p", "/usr/share/glos/shell", "ipc", "call", "desk", ...words]);
        if (kind === "files") Quickshell.execDetached(["sh", "-c", 'case $1 in downloads) exec glos-files "$(xdg-user-dir DOWNLOAD)" ;; *) exec glos-files "$1" ;; esac', "sh", rest]);
        else if (kind === "app") Quickshell.execDetached([rest]);
        else if (kind === "web") Quickshell.execDetached(["xdg-open", rest]);
        else if (["guide", "shoot", "film"].includes(kind)) desk(kind);
        else if (kind === "clips") desk("clips", "false");
        else if (kind === "emoji") desk("clips", "true");
        else if (kind === "spaces") desk("windows", "flat");
        else page.lead(where);
    }
    Repeater {
        id: parts
        model: Questions.all
        SetGroup {
            id: part
            required property var modelData
            title: modelData.name
            function place(ask: string): real { for (let i = 0; i < asks.count; i++) if (asks.itemAt(i)?.modelData[0] === ask) return asks.itemAt(i).mapToItem(page.contentItem, 0, 0).y; return -1; }
            Repeater {
                id: asks
                model: part.modelData.asks
                Item {
                    id: line
                    required property var modelData
                    readonly property bool open: page.open === modelData[0]
                    width: parent?.width ?? 0
                    height: 42 + (open ? answer.height + 14 : 0)
                    clip: true
                    Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Rectangle { visible: line.y > 1; width: parent.width; height: 1; color: Tone.line }
                    Press {
                        id: ask
                        width: parent.width; height: 42
                        name: line.modelData[0]
                        onUsed: page.toggle(name)
                        Rectangle { anchors { fill: parent; leftMargin: -8; rightMargin: -8; topMargin: 3; bottomMargin: 3 } radius: 9; color: Tone.under; visible: ask.lit || ask.activeFocus }
                        PageText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 30; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap; text: ask.name }
                        Glyph { anchors { right: parent.right; verticalCenter: parent.verticalCenter } size: 14; thick: 2.4; color: Tone.faint; path: "M6 9l6 6 6-6"; rotation: line.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: 180 } } }
                    }
                    Column {
                        id: answer
                        y: 40; width: parent.width - 30
                        spacing: 10
                        visible: line.height > 44
                        PageText { width: parent.width; text: line.modelData[2] }
                        PageButton { visible: line.modelData[3] !== ""; name: line.modelData[4]; onUsed: page.go(line.modelData[3]) }
                    }
                }
            }
        }
    }
}
