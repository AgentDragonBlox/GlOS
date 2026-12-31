import QtQuick
import QtQuick.Shapes

// A line icon, drawn on a 24 by 24 grid.
Shape {
    id: glyph

    property string path
    property color color: "white"
    property real thick: 2.2
    property real size: 16
    property bool solid: false

    width: size; height: size
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeColor: glyph.solid ? "transparent" : glyph.color
        strokeWidth: glyph.solid ? -1 : glyph.thick * glyph.size / 24
        fillColor: glyph.solid ? glyph.color : "transparent"
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        scale: Qt.size(glyph.size / 24, glyph.size / 24)
        PathSvg { path: glyph.path }
    }
}
