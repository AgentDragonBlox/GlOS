pragma Singleton
import QtQuick

// How a time of day is said: 14:05, or 2:05 PM when that was chosen.
QtObject {
    readonly property bool twelve: Settings.all.clock12 ?? false
    property bool ticking: true // for every clock. It has to start anew in another time zone
    function moved(): void { Date.timeZoneUpdated(); ticking = false; ticking = true }
    function time(d: date): string { return Qt.formatTime(d, twelve ? "h:mm AP" : "HH:mm") }
    function bare(d: date): string { return twelve ? Qt.formatTime(d, "h:mm AP").replace(/ .*/, "") : Qt.formatTime(d, "HH:mm") } // where it stands large
    function minutes(m: int): string { return time(new Date(2000, 0, 1, Math.floor(m / 60) % 24, m % 60)) } // since midnight
    function said(clock: string): string { const [h, m] = clock.split(":").map(Number); return isNaN(m) ? clock : minutes(h * 60 + m) } // from "14:05"
}
