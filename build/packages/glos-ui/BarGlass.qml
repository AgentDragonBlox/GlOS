import QtQuick

// The body of a floating bar: tint, lit edges and soft shadow. The bend behind it is the desktop's work.
ShaderEffect {
    property vector2d full: Qt.vector2d(width, height)
    property vector4d box: Qt.vector4d(0, 0, width, height)
    property real radius: box.w / 2
    property real night: Look.night ? 1 : 0
    property vector4d tint: Qt.vector4d(Look.barTint.r, Look.barTint.g, Look.barTint.b, Look.barTint.a)

    fragmentShader: "qrc:/glos/bar.frag.qsb"
}
