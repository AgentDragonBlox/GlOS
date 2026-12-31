pragma Singleton
import QtQuick

// The colours inside an app window: words, cards, wells and lines, for each glass by day and night.
QtObject {
    readonly property bool night: Look.night
    readonly property bool clear: !Look.black && !Look.blue

    // On the page
    readonly property color ink: night ? "#eef8ff" : "#04203a"
    readonly property color faint: night ? (clear ? "#b9c3cc" : "#a9c4dc") : "#456480"
    readonly property color paper: night ? (Look.black ? "#14171d" : clear ? Qt.rgba(11 / 255, 13 / 255, 17 / 255, Look.cover(0.60, 0.30)) : "#0c1c31") : "#fbfeff"
    readonly property color card: night ? (Look.black ? "#22262e" : clear ? Qt.rgba(1, 1, 1, 0.08) : "#172b45") : "#e8f4fb"
    readonly property color line: night ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 60 / 255, 120 / 255, 0.16)
    readonly property color well: night ? (clear ? Qt.rgba(0, 0, 0, 0.42) : Qt.rgba(3 / 255, 12 / 255, 28 / 255, 0.60)) : Qt.rgba(0, 70 / 255, 130 / 255, 0.17)
    readonly property color off: night ? Qt.rgba(130 / 255, 165 / 255, 200 / 255, 0.45) : Qt.rgba(40 / 255, 80 / 255, 120 / 255, 0.55)
    readonly property color under: Qt.rgba(120 / 255, 190 / 255, 235 / 255, 0.20) // what the pointer is on
    readonly property color wrong: night ? "#ffb4bf" : "#b3261e"

    // On the glass around it
    readonly property color glassInk: Look.dim ? "#f4faff" : "#04203a"
    readonly property color field: Look.black ? Qt.rgba(1, 1, 1, 0.11) : !night ? Qt.rgba(1, 1, 1, 0.66) : clear ? Qt.rgba(8 / 255, 10 / 255, 14 / 255, 0.46) : Qt.rgba(4 / 255, 16 / 255, 36 / 255, 0.55)
    readonly property color plate: Look.black || (night && clear) ? Qt.rgba(1, 1, 1, 0.17) : night ? Qt.rgba(150 / 255, 205 / 255, 1, 0.20) : Qt.rgba(1, 1, 1, 0.50)

    // How large the person wants to read, 1 being the size in the drawing.
    readonly property real text: Math.max(0.8, Math.min(1.5, (Settings.all.textSize ?? 100) / 100))
}
