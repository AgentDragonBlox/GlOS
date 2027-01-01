import QtQuick
import QtQuick.Shapes

// The battery in the right bar: filled as far as it is charged, with the charge in it.
// The number turns dark where the filling has reached it.
Item {
    id: mark
    property int charge: 0
    property bool charging: false
    property bool says: true // the number. Without it only the filling tells
    readonly property real body: width - 3.5
    property bool saving: false
    property bool fast: false
    readonly property color full: charge <= 15 && !charging ? "#ff9478" : saving ? "#ffc53d" : fast ? "#cdb0ff" : "white" // nearly empty, Saver, Fast
    height: 20

    component Inner: Item {
        id: inner
        property color ink: "white"
        width: mark.body; height: 17
        Row {
            anchors.centerIn: parent
            height: parent.height; spacing: 2
            Text { visible: mark.says; height: 17; verticalAlignment: Text.AlignVCenter; text: mark.charge; color: inner.ink; font { family: "Inter Variable"; pixelSize: 12; weight: Font.ExtraBold; letterSpacing: -0.2; features: ({ "tnum": 1 }) } }
            Shape {
                visible: mark.charging
                width: 8; height: 11; anchors.verticalCenter: parent.verticalCenter
                preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeWidth: -1; fillColor: inner.ink; PathSvg { path: "M5 0L0 6.200h3L2 11 8 4.600H4.700L6 0z" } }
            }
        }
    }

    Item {
        y: 1.5; width: parent.width; height: 17
        Rectangle { width: mark.body; height: parent.height; radius: 6; color: Qt.rgba(0, 22 / 255, 60 / 255, 0.34); border { width: 1; color: Qt.rgba(1, 1, 1, 0.6) } }
        Rectangle { x: mark.body + 1; y: 5.5; width: 2.5; height: 6; radius: 1.2; color: Qt.rgba(1, 1, 1, mark.charge > 98 ? 1 : 0.45) }
        Inner {}
        Item {
            width: mark.body * Math.max(0.06, mark.charge / 100); height: parent.height; clip: true
            Rectangle { width: mark.body; height: parent.height; radius: 6; color: mark.full; Behavior on color { ColorAnimation { duration: 200 } } }
            Inner { ink: "#0b3560" }
        }
    }
}
