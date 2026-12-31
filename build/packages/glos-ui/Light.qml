import QtQuick

// The hover light: the whole icon lit, slightly brighter right under the pointer.
// It lies over the bar and is drawn only while it can be seen.
ShaderEffect {
    property bool lit: false
    property vector2d full: Qt.vector2d(width, height)
    property real radius: height / 2
    property real at: 0
    property vector2d pointer: Qt.vector2d(at, height / 2)
    property real wide: 1
    property color hue: "#78dcff"
    readonly property vector3d tone: Qt.vector3d(hue.r, hue.g, hue.b)

    fragmentShader: "qrc:/glos/light.frag.qsb"
    opacity: lit ? (Look.night ? 0.78 : 1) : 0
    visible: opacity > 0
    Behavior on opacity {
        NumberAnimation { duration: lit ? 140 : 350; easing.type: Easing.OutCubic }
    }
}
