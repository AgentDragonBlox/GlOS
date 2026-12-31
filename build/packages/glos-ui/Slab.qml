import QtQuick

// One rounded piece on or of the glass: a panel, a button, a groove, a gadget.
// The item is the piece itself; its shadow reaches past it.
Item {
    id: slab

    property real radius: height / 2
    property color high: "transparent"
    property color base: high
    // Glossy buttons change colour at half their height.
    property bool glossy: false
    property color upper: glossy ? high : Qt.rgba((high.r + base.r) / 2, (high.g + base.g) / 2, (high.b + base.b) / 2, (high.a + base.a) / 2)
    property color lower: upper
    property vector3d lit: Qt.vector3d(0, 0, 0)
    property vector2d ring: Qt.vector2d(0, 0)
    property vector4d low: Qt.vector4d(0, 0, 0, 0)
    property vector3d dent: Qt.vector3d(0, 0, 0)
    property vector3d drop: Qt.vector3d(0, 0, 0)
    property real lip: 0
    property vector4d spot: Qt.vector4d(0, 0, 1, 1)
    property color spotHue: "transparent"

    ShaderEffect {
        readonly property real room: slab.drop.z > 0 ? Math.ceil((slab.drop.x + slab.drop.y) * 0.75) * 4 / 3 : 0
        anchors { fill: parent; margins: -room - (slab.lip > 0 ? 3 : 0) }
        property vector2d full: Qt.vector2d(width, height)
        property vector4d box: Qt.vector4d(-anchors.margins, -anchors.margins, slab.width, slab.height)
        property real radius: Math.min(slab.radius, slab.height / 2, slab.width / 2)
        property color c0: slab.high
        property color c1: slab.upper
        property color c2: slab.lower
        property color c3: slab.base
        property vector3d lit: slab.lit
        property vector2d ring: slab.ring
        property vector4d low: slab.low
        property vector3d dent: slab.dent
        property vector3d drop: slab.drop
        property real lip: slab.lip
        property vector4d spot: slab.spot
        property color spotHue: slab.spotHue
        fragmentShader: "qrc:/glos/slab.frag.qsb"
    }
}
