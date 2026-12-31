import QtQuick

// The clear glass of the gadgets on the desktop.
Slab {
    high: Look.black ? (Look.night ? Qt.rgba(4 / 255, 5 / 255, 8 / 255, Look.cover(0.24, 0.55)) : Qt.rgba(8 / 255, 10 / 255, 14 / 255, Look.cover(0.20, 0.55)))
        : Look.blue ? (Look.night ? Qt.rgba(8 / 255, 56 / 255, 124 / 255, Look.cover(0.24, 0.50)) : Qt.rgba(96 / 255, 180 / 255, 248 / 255, Look.cover(0.20, 0.55)))
        : Look.night ? Qt.rgba(15 / 255, 17 / 255, 21 / 255, Look.cover(0.17, 0.40)) : Qt.rgba(1, 1, 1, Look.cover(0.10, 0.45))
    lit: Qt.vector3d(1.5, 1, Look.dim ? 0.60 : 0.95)
    ring: Qt.vector2d(1, Look.dim ? 0.22 : 0.42)
    low: Qt.vector4d(12, 18, 12, Look.dim ? 0.30 : 0.70)
    drop: Qt.vector3d(8, 22, 0.26)
}
