import GlOS
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland

// The right bar: connection, sound and battery, then the time and date, then show desktop.
PanelWindow {
    id: panel

    readonly property rect bar: Qt.rect(20, 22, 244 + more, 60)
    readonly property int more: Fold.handy ? 33 : 0 // the keyboard on the screen

    anchors { right: true; bottom: true }
    implicitWidth: 288 + more
    implicitHeight: 102
    exclusionMode: ExclusionMode.Ignore
    margins.bottom: Desk.down ? -implicitHeight : 0 // Hyprland makes the slide of it
    WlrLayershell.layer: Desk.layer
    WlrLayershell.namespace: "glos-bar-tray"
    color: "transparent"
    Component.onCompleted: Desk.bars.push(panel)
    mask: Region { x: panel.bar.x; y: panel.bar.y; width: panel.bar.width; height: panel.bar.height; radius: 30; Region { x: panel.bar.x + 12; y: panel.bar.y + 30; width: panel.bar.width - 24; height: 50 } } // and the strip below, as for the left bar

    SystemClock { id: clock; precision: SystemClock.Minutes }

    BarGlass {
        anchors.fill: parent
        box: Qt.vector4d(panel.bar.x, panel.bar.y, panel.bar.width, panel.bar.height)
        radius: 30
        tint: Qt.vector4d(Desk.barTint.r, Desk.barTint.g, Desk.barTint.b, Desk.barTint.a)
    }

    Item {
        x: panel.bar.x; y: panel.bar.y
        width: panel.bar.width; height: panel.bar.height

        // One light for the whole bar: it follows the pointer, up to the time and date and past it.
        Light {
            id: light
            anchors.fill: parent
            lit: area.containsMouse || Desk.open === "control"
            wide: 1.15
            at: area.lastX
            pointer: Qt.vector2d(area.lastX, area.lastY)
        }

        Row {
            x: 19; anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            Item { visible: Fold.handy; width: 21; height: 20; Glyph { size: 20; thick: 2; path: "M2.500 6h19v12h-19zM8 14.500h8M6.500 10h.01M10.200 10h.01M13.800 10h.01M17.500 10h.01" } }
            // Wi-Fi with its strength, or the cable. Faint when there is no internet.
            Item {
                width: 20; height: 20
                Glyph { size: 20; thick: 2; path: Machine.wifi && !Machine.cable ? Icons.wifi : Icons.cable; opacity: Machine.cable ? 1 : 0.35 }
                Glyph { size: 20; thick: 2; visible: Machine.network !== null && !Machine.cable; path: [Icons.wifi1, Icons.wifi2 + Icons.wifi1, Icons.wifi][Math.max(0, Machine.signal - 1)] }
            }
            Glyph { size: 20; thick: 2; path: Icons.speaker + (Machine.silent ? Icons.mute : Icons.loud) }
            Item {
                width: 20; height: 20
                Glyph { visible: !Machine.hasBattery; size: 20; thick: 2; path: Icons.plug }
                Glyph { visible: Machine.hasBattery; size: 20; thick: 2; path: Icons.battery }
                Glyph { visible: Machine.hasBattery && !Machine.charging; size: 20; thick: 2; color: Machine.charge <= 15 ? "#ffb199" : "white"; path: ["", "M6 11v2", "M6 11v2M9 11v2", "M6 11v2M9 11v2M12 11v2", "M6 11v2M9 11v2M12 11v2M15 11v2"][Machine.charge < 5 ? 0 : Machine.charge < 35 ? 1 : Machine.charge < 65 ? 2 : Machine.charge < 95 ? 3 : 4] }
                Glyph { visible: Machine.hasBattery && Machine.charging; size: 20; solid: true; path: "M11.500 8.800L7 12.600h3l-1 2.900 4.600-3.900h-3l1-2.800z" }
            }
        }

        Item {
            x: 110 + panel.more; y: 4
            width: 108; height: 52
            layer.enabled: true
            // Twice the size, so the letters stay sharp.
            layer.textureSize: Qt.size(width * 4, height * 4)
            layer.smooth: true
            layer.mipmap: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 28 / 255, 72 / 255, 1)
                shadowOpacity: area.containsMouse ? 0.95 : 0.55
                shadowBlur: 0.14
                shadowVerticalOffset: 1
                Behavior on shadowOpacity { NumberAnimation { duration: 200 } }
            }
            Text {
                y: 8
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                height: 20; verticalAlignment: Text.AlignVCenter
                text: Qt.formatTime(clock.date, "HH:mm")
                color: "white"
                font { family: "Inter Variable"; pixelSize: 17; weight: Font.Bold; letterSpacing: -0.17; features: ({ "tnum": 1 }) }
            }
            Text {
                y: 28
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                height: 16; verticalAlignment: Text.AlignVCenter
                text: Qt.formatDate(clock.date, "ddd d MMM")
                color: "white"
                font { family: "Inter Variable"; pointSize: 9.375; weight: Font.Bold }
            }
        }

        // Show desktop.
        Shape {
            x: 213 + panel.more; y: 7
            width: 24; height: 46
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: Qt.rgba(1, 1, 1, (Look.night ? 0.08 : 0.16) + (area.atEnd ? 0.16 : 0))
                PathSvg { path: "M5 0A19 19 0 0 1 24 19V27A19 19 0 0 1 5 46A5 5 0 0 1 0 41V5A5 5 0 0 1 5 0Z" }
            }
        }

        MouseArea {
            id: area
            property real lastX: 61
            property real lastY: 30
            width: parent.width; height: parent.height + 20
            hoverEnabled: true
            readonly property bool atEnd: containsMouse && lastX > 211 + panel.more
            readonly property bool atKeys: containsMouse && Fold.handy && lastX < 46
            onPositionChanged: mouse => { lastX = mouse.x; lastY = mouse.y }
            onClicked: { if (atKeys) { Desk.typed = Desk.typing = true; } else if (atEnd) Windows.showDesktop(); else Desk.toggle("control"); }
            onWheel: wheel => { if (Machine.speaker) Machine.setVolume(Machine.volume + (wheel.angleDelta.y > 0 ? 5 : -5)) }
            Accessible.role: Accessible.Button
            Accessible.name: "Control Centre"
            onEntered: { lastX = mouseX; lastY = mouseY }
        }
    }
}
