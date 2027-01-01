import GlOS
import QtQuick
import QtQuick.Shapes

// The connection ("net") and the sound ("sound") in the right bar, as solid as the battery beside them (BatteryMark).
// What is not reached stays faint: a bar of the Wi-Fi, or as much of the loudspeaker as the volume is below 100.
Item {
    id: mark
    property string kind: "net"
    property int level: 0 // 0 to 4 for Wi-Fi, 0 to 100 for the sound
    property bool cable: false
    property bool off: false // muted. Turned down to 0 it is only empty
    readonly property color faint: Qt.rgba(1, 1, 1, 0.36)
    width: 20; height: 20

    component Arc: Shape {
        id: arc
        property real reach
        property real spread: 86
        property color ink
        property point from
        property real facing: -90
        property real thick: 2.2
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: arc.ink; strokeWidth: arc.thick; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: arc.from.x; centerY: arc.from.y; radiusX: arc.reach; radiusY: arc.reach; startAngle: arc.facing - arc.spread / 2; sweepAngle: arc.spread }
        }
    }
    component Speaker: Item {
        id: speaker
        property color ink: "white"
        width: 20; height: 20
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeWidth: -1; fillColor: speaker.ink; PathSvg { path: "M2.600 7.100h2.500L9.300 3.500c.650-.550 1.500-.150 1.500.700v11.600c0 .850-.850 1.250-1.500.700L5.100 12.900H2.600C1.700 12.900 1 12.200 1 11.300V8.700C1 7.800 1.700 7.100 2.600 7.100z" } }
        }
        Arc { visible: !mark.off; from: Qt.point(9.8, 10); facing: 0; spread: 80; thick: 2.3; reach: 4.6; ink: speaker.ink }
        Arc { visible: !mark.off; from: Qt.point(9.8, 10); facing: 0; spread: 80; thick: 2.3; reach: 8.9; ink: speaker.ink }
    }

    Glyph { visible: mark.kind === "net" && mark.cable; size: 20; thick: 2.6; path: Icons.cable; opacity: mark.level > 0 ? 1 : 0.36 }
    Item {
        visible: mark.kind === "net" && !mark.cable
        anchors.fill: parent
        Repeater {
            model: 3
            Arc { required property int index; from: Qt.point(10, 16.4); reach: 5.2 + index * 4; ink: mark.level > index + 1 ? "white" : mark.faint }
        }
        Rectangle { x: 8; y: 14.4; width: 4; height: 4; radius: 2; color: mark.level > 0 ? "white" : mark.faint }
    }
    Speaker { visible: mark.kind === "sound"; ink: mark.faint }
    Item {
        visible: mark.kind === "sound" && !mark.off
        x: 1; width: 18.9 * Math.min(1, mark.level / 100); height: 20
        clip: true
        Speaker { x: -1 }
    }
    Shape {
        visible: mark.kind === "sound" && mark.off
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath { strokeColor: "white"; strokeWidth: 2.2; fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathSvg { path: "M14.200 7.600l4.800 4.800M19 7.600l-4.800 4.800" } }
    }
}
