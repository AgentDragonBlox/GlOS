pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// What is being printed, for the sheet of paper beside the clock and its card, and what a person has to know about it.
Singleton {
    id: printing
    readonly property var jobs: watch.jobs
    readonly property bool on: jobs.length > 0
    readonly property bool stuck: jobs.some(j => j.stopped || j.broken)
    // How much of the first one is out, from 0 to 1. Not every program says how many pages there are.
    readonly property real part: { const j = jobs.find(j => j.moving) ?? jobs[0]; return !j ? 0 : j.pages > 0 ? Math.min(1, (j.page ?? 0) / j.pages) : ((j.page ?? 0) % 4 + 1) / 5 }
    function stop(id: int): void { watch.stop(id) }
    // What gets it going again, when a person has to say so: its safety key is not the one from last time, or it was paused.
    function fix(j: var): var {
        const run = (...words) => () => Quickshell.execDetached(words);
        return j.fix === "trust" ? { text: "It is mine", invoke: run("pkexec", "/usr/lib/glos/glos-admin", "printer", j.printer) } : j.fix === "go" ? { text: "Continue", invoke: run("cupsenable", j.printer) } : null;
    }
    function plain(name: string): string { return name.replace(/_+/g, " ").trim() }
    function word(j: var): string { return j.trouble && j.stopped ? j.trouble : j.broken ? "It could not be printed" : !j.moving ? "Waiting" : !j.page ? "Starting" : j.pages > 0 ? `Page ${Math.min(j.pages, j.page)} of ${j.pages}` : `Page ${j.page}` }

    property var told: ({}) // by job: the notice about its trouble
    Printers {
        id: watch
        watching: true
        onJobsChanged: {
            for (const j of jobs) {
                const what = j.stopped ? j.trouble : j.broken ? "It could not be printed" : "", old = printing.told[j.id];
                if (old?.text === what || (!old && !what)) continue;
                if (old) { Notices.drop(old); delete printing.told[j.id]; }
                if (what) { const n = { title: printing.plain(j.printer), text: what, icon: "", glyph: "printer", actions: [printing.fix(j), { text: "Stop printing", invoke: () => printing.stop(j.id) }].filter(a => a), urgent: false, own: true, stay: 12000 }; Notices.add(n); printing.told[j.id] = n; }
            }
            for (const id in printing.told) if (!jobs.some(j => j.id === Number(id))) { Notices.drop(printing.told[id]); delete printing.told[id]; }
        }
        onEnded: (job, printed) => { if (!printed) Notices.add({ title: job.title || printing.plain(job.printer), text: "It could not be printed", icon: "", glyph: "printer", actions: [], urgent: false, own: true, stay: 10000 }) }
    }
    // An older printer on a cable gets its driver by itself.
    property var last: null
    FileView {
        id: driver
        path: "/run/glos-printer/now"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoadFailed: printing.seen = true
        onLoaded: {
            const [step, name] = text().trim().split("\t"), first = !printing.seen;
            printing.seen = true;
            if (first && step !== "get") return; // that was before
            const words = { get: "Getting its driver\u2026", ready: "Ready to print", wait: "Its driver comes when you are online", none: "There is no driver for this printer" }[step];
            if (!words || printing.last?.text === words) return;
            if (printing.last) Notices.drop(printing.last);
            Notices.add(printing.last = { title: name, text: words, icon: "", glyph: "printer", actions: [], urgent: false, own: true, stay: step === "get" ? 20000 : 8000 });
        }
    }
    property bool seen: false
}
