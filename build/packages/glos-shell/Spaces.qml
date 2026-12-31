pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Several desktops: each screen has its own row of them. One more is made by going past the last, and an empty one goes when it is left.
Singleton {
    id: spaces
    function on(screen: var): var { return Hyprland.workspaces.values.filter(w => w.id > 0 && w.monitor?.name === screen?.name).sort((a, b) => a.id - b.id) }
    function windows(space: var): var { return Windows.all.filter(w => Windows.inHyprland(w)?.workspace?.id === space.id) }
    function shown(window: var): bool { const s = Windows.inHyprland(window)?.workspace; return s?.active ?? false }
    // to: "next", "back", "new", a place from 1, or "id:" and its number. window: takes this one along. stay: but does not go there.
    function go(to: string, window: var, stay: bool): void {
        const act = () => Desk.tell(`glos_space("${to}", ${window ? `"${Windows.address(window)}"` : "nil"}, ${stay ? "true" : "false"})`);
        if (Desk.view && !stay) { Desk.leaveView(""); later.act = act; later.restart(); } else act();
    }
    Timer { id: later; property var act; interval: 90; onTriggered: act() }
}
