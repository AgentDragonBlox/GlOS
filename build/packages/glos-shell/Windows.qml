pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// The open windows, and putting them away. Hyprland has no minimised windows,
// so they wait in a hidden space of their own, "away".
Singleton {
    id: windows

    // Without the window that chooses a file for another app: that one belongs to the app.
    readonly property var all: ToplevelManager.toplevels.values.filter(w => !/^(glos-picker|xdg-desktop-portal-gtk)$/.test(w.appId))
    property var hiddenByDesktop: []

    // The apps on the taskbar: those that are pinned, then every other app with a window open. And the windows in that order.
    readonly property var guests: {
        const seen = [];
        for (const w of all) {
            const app = Apps.of(w.appId);
            if (!Apps.bar.includes(app) && !seen.some(a => a.name === app.name)) seen.push(app);
        }
        return seen;
    }
    readonly property var every: [...Apps.bar, ...guests]
    // On a narrow screen, such as a laptop held upright, pinned ones that are not open leave the bar first.
    readonly property var apps: {
        const room = Math.max(3, Math.floor((Desk.wide - 34 - Desk.trayWide - 549) / 54) + 9), out = [...every];
        for (let i = out.length - 1; i >= 0 && out.length > room; i--)
            if (Apps.bar.includes(out[i]) && !all.some(w => Apps.of(w.appId) === out[i])) out.splice(i, 1);
        return out.slice(0, room);
    }
    readonly property real barWide: Math.ceil((72 + 53 * apps.length) / 3) * 3 // of the left bar. On whole screen dots at 4/3 scale
    readonly property var inOrder: { const names = every.map(a => a.folder ? "" : a.name), at = w => names.indexOf(Apps.of(w.appId).name); return [...all].sort((a, b) => at(a) - at(b) || all.indexOf(a) - all.indexOf(b)) }

    function inHyprland(window) { return Hyprland.toplevels.values.find(t => t.wayland === window) ?? null }
    function isAway(window: var): bool { return inHyprland(window)?.workspace?.name === "special:away" }
    function address(window: var): string { return "0x" + (inHyprland(window)?.address ?? "0") }

    function away(window: var): void { Desk.tell(`glos_away("${address(window)}")`) }
    function show(window: var): void {
        if (Desk.view)
            Desk.leaveView(address(window));
        else if (isAway(window))
            Desk.tell(`glos_back("${address(window)}")`);
        else
            window.activate();
    }

    // The first click hides every window, the next one brings the same ones back.
    function showDesktop(): void {
        Desk.close();
        Desk.leaveView("");
        const up = all.filter(w => !isAway(w) && Spaces.shown(w));
        if (up.length) {
            hiddenByDesktop = up;
            up.forEach(away);
        } else {
            hiddenByDesktop.filter(w => all.includes(w)).forEach(show);
            hiddenByDesktop = [];
        }
    }
}
