import QtQuick
import QtQuick.Effects

// White words on glass: a soft dark shade behind them, so they read on anything. The words stay sharp.
Item {
    id: shaded

    default property alias contents: words.data
    property color shade: Qt.rgba(0, 32 / 255, 84 / 255, 1)
    property real strength: 0.62

    MultiEffect {
        anchors.fill: words
        source: words
        blurEnabled: true
        blurMax: 8
        blur: 0.55
        colorization: 1
        colorizationColor: shaded.shade
        opacity: shaded.strength
        transform: Translate { y: 1 }
    }
    Item { id: words; anchors.fill: parent }
}
