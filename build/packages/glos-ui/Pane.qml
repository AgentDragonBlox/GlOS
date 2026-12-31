import QtQuick

// The light panel on a sheet, for lists that are read in dark letters.
Slab {
    radius: 20
    high: Qt.rgba(1, 1, 1, Look.black ? Look.cover(0.72, 0.24) : Look.blue ? Look.cover(0.62, 0.24) : Look.cover(0.46, 0.40))
    base: Qt.rgba(236 / 255, 248 / 255, 1, Look.black ? Look.cover(0.68, 0.28) : Look.blue ? Look.cover(0.56, 0.28) : Look.cover(0.42, 0.44))
    lit: Qt.vector3d(1, 0.8, 0.95)
    ring: Qt.vector2d(0.8, 0.40)
    drop: Qt.vector3d(1, 5, 0.20)
}
