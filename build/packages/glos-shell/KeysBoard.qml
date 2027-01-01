import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// The keyboard on the screen, for any app. It comes by itself when a text field is touched on a laptop that is folded back.
PanelWindow {
    id: board

    // Hyprland does not tell that a field is gone when no window is left in front, so that is looked at here.
    readonly property bool wanted: typist.wanted && (ToplevelManager.activeToplevel !== null || Desk.open !== "" || Desk.asking || Desk.writing)
    readonly property int free: 38 // room for the shadow around the glass
    visible: Desk.there && (Desk.typing || pad.touched) && !Desk.locked // it stays until the finger on it has left, or the next touch anywhere on the desktop would be lost
    screen: Desk.keysOn
    anchors.bottom: true
    margins.bottom: 12 - free
    implicitWidth: Fold.wide(screen?.width ?? 1440, pad.grow) + 2 * free
    implicitHeight: pad.implicitHeight + 24 + 2 * free
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glos-keys"
    mask: Region { x: board.free; y: board.free; width: board.width - 2 * board.free; height: board.height - 2 * board.free; radius: 28 }
    Component.onCompleted: Desk.bars.push(board) // a touch on it closes no menu

    Typist {
        id: typist
        layout: Boards.now
        on: Fold.handy
    }
    readonly property bool nobody: ToplevelManager.activeToplevel === null && Desk.open === "" && !Desk.asking && !Desk.writing
    onNobodyChanged: if (nobody) empty.restart(); else empty.stop()
    Timer { id: empty; interval: 120; onTriggered: typist.lost() } // or the next app would bring the keyboard for a field that is gone
    // The app says for a moment that nothing is wanted when the person goes from one field to the next.
    onWantedChanged: { if (wanted) { leave.stop(); if (!Desk.noTyping) come.restart(); } else { come.stop(); leave.restart(); } }
    Timer { id: come; interval: 60; onTriggered: if (Fold.handy && !Desk.typing && Desk.open !== "start") { Desk.typing = true; Desk.typed = false; } }
    Timer { id: leave; interval: 260; onTriggered: { Desk.noTyping = false; if (!Desk.typed) Desk.typing = false; } }
    // Put away, it comes back when the person taps where they write. The glass plugin tells of taps; an app that then leaves its field says so in time.
    Connections { target: Hyprland; enabled: Fold.handy; function onRawEvent(event) { if (event.name === "glos" && event.data === "tap" && !Desk.typing) again.restart(); } }
    Timer { id: again; interval: 160; onTriggered: if (board.wanted && Fold.handy) { Desk.noTyping = false; come.restart(); } }
    Connections { target: Desk; function onOpenChanged() { board.menu(); } }
    // Search is there to be typed in. Afterwards a keyboard that was put away before stays away.
    property bool inMenu: false
    property bool wasAway: false
    function menu(): void {
        if (Desk.open !== "") {
            if (!inMenu) wasAway = Desk.noTyping;
            inMenu = true; Desk.noTyping = false;
            if (wanted) come.restart();
        } else if (inMenu) {
            inMenu = false;
            if (wasAway) { come.stop(); Desk.noTyping = true; Desk.typing = false; }
        }
    }
    Connections { target: Fold; function onHandyChanged() { if (!Fold.handy) Desk.typing = false; } }
    onVisibleChanged: { if (visible) pad.fresh(); Desk.tell(`glos_keys(${visible ? Desk.keysTop : 0}, "${screen?.name ?? ""}")`) }
    readonly property int begins: visible ? Desk.keysTop : 0
    onBeginsChanged: if (visible) Desk.tell(`glos_keys(${begins}, "${screen?.name ?? ""}")`)
    Binding { target: Desk; property: "keysTop"; value: (board.screen?.height ?? 810) - 12 - pad.implicitHeight - 24 }

    Sheet { x: board.free; y: board.free; width: board.width - 2 * board.free; height: board.height - 2 * board.free; radius: 28 }
    KeysPad {
        id: pad
        x: board.free + 12; y: board.free + 12
        width: board.width - 2 * board.free - 24
        shown: board.visible
        grow: Fold.grow(board.screen?.width ?? 1440, (board.screen?.height ?? 810) * 0.4)
        letters: typist.rows
        numbers: typist.numbers
        onWrote: (character, ctrl, alt) => typist.write(character, ctrl, alt)
        onPressed: (key, shift, ctrl, alt) => typist.press(key, shift, ctrl, alt)
        onAway: { Desk.noTyping = board.wanted; Desk.typing = false; }
    }
}
