import GlOS
import QtQuick

// The one blue button: what happens next.
Press {
    id: button
    height: 38
    opacity: enabled ? 1 : 0.5
    Slab {
        anchors.fill: parent
        glossy: true
        high: button.lit ? "#46a1ec" : "#2f8fe0"; upper: button.lit ? "#1f7fd6" : "#1470c4"; lower: button.pressed ? "#084f94" : "#0a5fb0"; base: button.lit ? "#2b93e4" : "#1c80d2"
        lit: Qt.vector3d(1, 0, 0.7)
        drop: Qt.vector3d(2, 6, 0.35)
    }
    Words { anchors.fill: parent; align: Text.AlignHCenter; weight: Font.DemiBold; size: button.height < 38 ? 13 : 14; text: button.name }
}
