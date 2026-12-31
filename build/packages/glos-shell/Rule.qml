import QtQuick

// A thin line between groups, fading out at both ends.
Item {
    id: rule
    property bool dark: false
    readonly property color middle: dark ? Qt.rgba(0, 60 / 255, 120 / 255, 0.24) : Qt.rgba(1, 1, 1, 0.42)
    readonly property color end: dark ? Qt.rgba(0, 60 / 255, 120 / 255, 0) : Qt.rgba(1, 1, 1, 0.12)

    height: dark ? 7 : 9
    Rectangle {
        x: rule.dark ? 10 : 12
        y: rule.dark ? 3 : 4
        width: parent.width - 2 * x; height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: rule.end }
            GradientStop { position: rule.dark ? 0.2 : 0.5; color: rule.middle }
            GradientStop { position: rule.dark ? 0.8 : 0.5; color: rule.middle }
            GradientStop { position: 1; color: rule.end }
        }
    }
}
