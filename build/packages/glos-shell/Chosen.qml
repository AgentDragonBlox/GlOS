import GlOS
import QtQuick

// The blue-white light on a row of a light panel.
Slab {
    radius: 14
    high: Qt.rgba(1, 1, 1, 0.85)
    base: Qt.rgba(176 / 255, 222 / 255, 250 / 255, 0.70)
    lit: Qt.vector3d(1.5, 0.5, 0.70)
    ring: Qt.vector2d(1, 0.35)
}
