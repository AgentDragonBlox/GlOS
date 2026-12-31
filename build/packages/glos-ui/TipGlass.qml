import QtQuick

// The clear glass of the small things that pop up from the bars.
Slab {
    high: Look.barTint
    lit: Qt.vector3d(1, 0.7, Look.night ? 0.60 : 0.90)
    ring: Qt.vector2d(0.8, Look.night ? 0.18 : 0.30)
    low: Qt.vector4d(5, 7, 6, Look.night ? 0.25 : 0.50)
    drop: Qt.vector3d(4, 12, 0.24)
}
