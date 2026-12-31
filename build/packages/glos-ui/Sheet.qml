import QtQuick

// The frosted glass of the menus: start menu, search, Control Centre and notices.
// The frosting itself is the desktop's work. The item is the sheet; its shadow reaches 40 past it.
Item {
    id: sheet

    property real radius: 28
    property vector3d drop: Qt.vector3d(16, 38, 0.34)
    property bool calm: false // no slanted reflections

    readonly property color upper: Look.black ? Qt.rgba(14 / 255, 17 / 255, 23 / 255, Look.cover(0.32, 0.40))
        : Look.blue ? Qt.rgba(10 / 255, 98 / 255, 196 / 255, Look.cover(Look.night ? 0.20 : 0.34, 0.40))
        : Qt.rgba(6 / 255, 34 / 255, 66 / 255, Look.cover(0.12, 0.40))
    readonly property color lower: Look.black ? Qt.rgba(3 / 255, 5 / 255, 9 / 255, Look.cover(0.46, 0.36))
        : Look.blue ? Qt.rgba(0, 70 / 255, 160 / 255, Look.cover(Look.night ? 0.24 : 0.40, 0.40))
        : upper

    ShaderEffect {
        anchors { fill: parent; margins: -40 }
        property vector2d full: Qt.vector2d(width, height)
        property vector4d box: Qt.vector4d(40, 40, sheet.width, sheet.height)
        property real radius: sheet.radius
        property real dim: Look.dim ? 1 : 0
        property real black: Look.black ? 1 : 0
        property color upper: sheet.upper
        property color lower: sheet.lower
        property vector3d drop: sheet.drop
        property real calm: sheet.calm ? 1 : 0
        fragmentShader: "qrc:/glos/sheet.frag.qsb"
    }
}
