pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What the help knows: [{ name, asks: [[question, other words, answer, where the button goes, its name]] }]
Singleton {
    id: questions
    property var all: []
    readonly property var flat: [].concat(...all.map(g => g.asks))
    // Those that have most of the words.
    function like(want: string): var {
        const words = SetIndex.split(want).filter(w => !SetIndex.skip.includes(w) && w.length > 2).map(w => SetIndex.stem(w));
        if (!words.length) return [];
        return flat.map((q, n) => { const own = SetIndex.split(q[0] + " " + q[1]).map(w => SetIndex.stem(w)); return [words.filter(w => own.some(o => o === w || w.length > 3 && o.startsWith(w))).length / words.length, q, n]; })
            .filter(h => h[0] > 0.6).sort((a, b) => b[0] - a[0] || a[2] - b[2]).slice(0, 3).map(h => h[1]);
    }
    FileView { path: Quickshell.shellPath("help.json"); blockLoading: true; onLoaded: questions.all = JSON.parse(text()) }
}
