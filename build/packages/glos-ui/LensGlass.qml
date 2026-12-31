import QtQuick

// A piece of thick glass on a still picture: the sign-in and lock screens, where nothing but the wallpaper is ever behind it.
Item {
    id: lens

    property var view // the picture, as a texture
    property vector2d at // where this piece lies on it
    property vector2d room
    property real radius: height / 2
    property real rim: 22
    property real soft: 1.6
    property vector4d pull
    property string glass: "clear"
    property bool night: false
    property bool well: false // something to type in: a little deeper
    readonly property bool black: glass === "black"
    readonly property bool blue: glass === "blue"
    function tint(r: int, g: int, b: int, a: real): color { return Qt.rgba(r / 255, g / 255, b / 255, a) }

    Slab { // the shadow lies under the glass
        anchors.fill: parent
        radius: lens.radius
        drop: Qt.vector3d(8, 22, lens.night ? 0.34 : 0.24)
    }
    ShaderEffect {
        anchors.fill: parent
        property var src: lens.view
        property vector2d size: Qt.vector2d(width, height)
        property vector2d at: lens.at
        property vector2d room: lens.room
        property real radius: Math.min(lens.radius, height / 2)
        property real rim: lens.rim
        property real soft: lens.soft
        property vector4d pull: lens.pull
        property vector3d grade: lens.black ? Qt.vector3d(0.5, lens.night ? 0.62 : 0.46, 1.1)
            : Qt.vector3d(lens.blue ? 1.7 : 1.45, lens.well ? (lens.night ? 0.9 : lens.blue ? 0.74 : 0.82) : lens.night ? 1.08 : 0.82, 1.1)
        property vector3d sheen: Qt.vector3d(lens.black || lens.night ? 0.12 : 0.17, lens.black ? 0.06 : lens.night ? 0.07 : 0.11, lens.black ? 0.08 : lens.night ? 0.1 : 0.16)
        fragmentShader: "qrc:/glos/lens.frag.qsb"
    }
    Slab {
        anchors.fill: parent
        radius: lens.radius
        high: lens.black ? lens.tint(10, 12, 18, 0.18)
            : lens.blue ? (lens.well ? lens.tint(6, 92, 204, lens.night ? 0.28 : 0.4) : lens.tint(20, 120, 226, lens.night ? 0.17 : 0.23))
            : lens.well ? (lens.night ? lens.tint(6, 50, 104, 0.14) : lens.tint(0, 96, 184, 0.3)) : Qt.rgba(1, 1, 1, 0.05)
        base: lens.black ? lens.tint(4, 6, 10, 0.28)
            : lens.blue ? (lens.well ? lens.tint(0, 66, 166, lens.night ? 0.36 : 0.48) : lens.tint(0, 74, 176, lens.night ? 0.27 : 0.33))
            : lens.well ? (lens.night ? lens.tint(6, 40, 84, 0.24) : lens.tint(0, 80, 164, 0.4)) : Qt.rgba(1, 1, 1, 0.01)
        lit: Qt.vector3d(1.4, 0.8, lens.night ? 0.78 : 0.95)
        ring: Qt.vector2d(1, lens.night ? 0.2 : 0.32)
        low: Qt.vector4d(1.2, 0.8, 0, lens.night ? 0.45 : 0.72)
    }
}
