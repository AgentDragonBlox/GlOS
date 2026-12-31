pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// What plays music or a film right now, or did last. The gadget and the keys for it on the keyboard go by this.
Singleton {
    id: music
    readonly property var playing: Mpris.players.values.find(p => p.isPlaying) ?? null
    property var last: null
    onPlayingChanged: if (playing) last = playing
    readonly property var player: playing ?? (Mpris.players.values.includes(last) ? last : Mpris.players.values[0] ?? null)
    function use(what: string): void {
        const p = player;
        if (!p) return;
        if (what === "play" && p.canTogglePlaying) p.togglePlaying();
        else if (what === "stop") { if (p.canControl) p.stop(); }
        else if (what === "next" && p.canGoNext) p.next();
        else if (what === "back" && p.canGoPrevious) p.previous();
    }
}
