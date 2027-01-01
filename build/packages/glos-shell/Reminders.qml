import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Says when something in the calendar is about to begin: ten minutes before, or in the morning when it lasts all day.
Scope {
    id: reminders
    property var soon: [] // the next day's events: { key, name, start (seconds), hour, all }
    property var told: ({})
    readonly property bool wanted: Settings.all.calendarRemind ?? true

    function look(): void {
        const now = Date.now() / 1000;
        for (const e of soon) {
            const from = e.all ? e.start + 9 * 3600 : e.start - 600, until = e.all ? e.start + 21 * 3600 : e.start + 300;
            if (told[e.key] || now < from || now > until) continue;
            told[e.key] = true;
            const left = Math.round((e.start - now) / 60);
            if (wanted) Notices.add({ title: e.name, text: e.all ? "Today" : left > 1 ? "In " + left + " minutes, at " + When.said(e.hour) : left >= 0 ? "Now, at " + When.said(e.hour) : "It began at " + When.said(e.hour), icon: "calendar", glyph: "", actions: [], urgent: false, sound: "remind", stay: 12000, go: () => Quickshell.execDetached(["glos-calendar", e.day]) });
        }
    }
    Process {
        id: ask
        command: ["glos", "-soon"]
        stdout: StdioCollector { onStreamFinished: { try { reminders.soon = JSON.parse(text); } catch (e) { reminders.soon = []; } reminders.look(); } }
    }
    FileView { path: Quickshell.env("HOME") + "/.local/share/glos/calendar.ics"; watchChanges: true; printErrors: false; onFileChanged: { reload(); again.restart() } onLoaded: again.restart() }
    Timer { id: again; interval: 400; onTriggered: ask.running = true }
    SystemClock { id: clock; enabled: When.ticking; precision: SystemClock.Minutes; onDateChanged: date.getMinutes() % 5 === 0 ? ask.running = true : reminders.look() }
    Component.onCompleted: ask.running = true
}
