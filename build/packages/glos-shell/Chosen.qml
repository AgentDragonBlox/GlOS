import GlOS
import QtQuick

// The light on a row of a glass panel.
Slab {
    radius: 14
    high: Qt.rgba(1, 1, 1, 0.26)
    base: Qt.rgba(1, 1, 1, 0.14)
    lit: Qt.vector3d(1, 0.7, 0.6)
    ring: Qt.vector2d(0.8, 0.24)
}
