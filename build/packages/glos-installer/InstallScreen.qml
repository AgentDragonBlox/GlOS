import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// The welcome and the goodbye, straight on the wallpaper, like the sign-in screen.
PanelWindow {
    id: screen
    readonly property bool done: Plan.at === "done"
    visible: Plan.at === "hello" || done
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "black"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glos-install"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    onVisibleChanged: if (visible) first.forceActiveFocus()

    component Words: Text {
        property real size: 16
        property int firm: 570
        color: "white"
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        font { family: "Inter Variable"; pointSize: size * 0.75; variableAxes: ({ wght: firm, opsz: Math.max(14, Math.min(32, size)) }) }
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 32 / 255, 80 / 255, 1); shadowOpacity: 0.72; shadowBlur: 0.45; blurMax: 24; shadowVerticalOffset: 1 }
    }
    component Pill: Press {
        id: pill
        property bool lead: false
        width: 210; height: 48
        LensGlass {
            anchors.fill: parent
            view: picture
            room: Qt.vector2d(all.width, all.height)
            at: { middle.x; middle.y; buttons.y; return pill.mapToItem(all, 0, 0) }
            glass: Look.glass; night: Look.night
            well: true // white words lie on it, and behind it is the brightest part of the sky
            rim: 22; soft: 1.6
            pull: Qt.vector4d(-34, -60, -34, -60)
            Slab { visible: pill.lead; anchors.fill: parent; high: Qt.rgba(30 / 255, 136 / 255, 232 / 255, 0.80); base: Qt.rgba(8 / 255, 92 / 255, 190 / 255, 0.86); lit: Qt.vector3d(1.4, 0.8, 0.95); ring: Qt.vector2d(1, 0.3) }
        }
        Rectangle { anchors.fill: parent; radius: 24; color: Qt.rgba(1, 1, 1, pill.containsMouse ? 0.12 : 0); Behavior on color { ColorAnimation { duration: 140 } } }
        Rectangle { visible: pill.activeFocus; anchors { fill: parent; margins: -4 } radius: 28; color: "transparent"; border { width: 2.5; color: "white" } }
        Words { anchors.centerIn: parent; size: 16; firm: 650; text: pill.name }
    }

    Item {
        id: all
        anchors.fill: parent
        Item { id: wall; anchors.fill: parent; Image { anchors.fill: parent; source: Look.night ? "night.jpg" : "day.jpg"; fillMode: Image.PreserveAspectCrop; asynchronous: false } }
        ShaderEffectSource { id: picture; sourceItem: wall; visible: false }
        FocusScope {
            id: middle
            anchors.centerIn: parent
            width: 640; height: things.height
            focus: true
            Column {
                id: things
                width: parent.width
                Image {
                    visible: !screen.done
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 216; height: 76
                    source: "icons/install-name.png"; mipmap: true
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 34 / 255, 90 / 255, 1); shadowOpacity: 0.45; shadowBlur: 0.5; blurMax: 18; shadowVerticalOffset: 2 }
                }
                Item {
                    visible: screen.done
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 92; height: 92
                    Rectangle { anchors.fill: parent; radius: 46; color: Qt.rgba(1, 1, 1, Look.night ? 0.14 : 0.7) }
                    Image { anchors.centerIn: parent; width: 80; height: 80; source: "icons/install-mark.png"; mipmap: true }
                }
                Item { width: 1; height: 20 }
                Words { width: parent.width; size: screen.done ? 28 : 24; font.letterSpacing: -0.5; text: screen.done ? "GlOS is ready" : "Welcome" }
                Words { visible: screen.done; width: parent.width; topPadding: 6; wrapMode: Text.Wrap; text: "Restart now, and take out the USB stick when the screen goes dark." + (Plan.notes.includes("drivers") ? "\nSome drivers are missing. Connect to the internet and look for updates in Settings to get them." : "") }
                Item { visible: Plan.key !== ""; width: 1; height: 26 }
                LensGlass { // seen only here, and only now
                    visible: Plan.key !== ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 660; height: 124; radius: 34
                    view: picture
                    room: Qt.vector2d(all.width, all.height)
                    at: { middle.x; middle.y; y; return mapToItem(all, 0, 0) }
                    glass: Look.glass; night: Look.night
                    well: true
                    rim: 24; soft: 1.6
                    pull: Qt.vector4d(-34, -60, -34, -60)
                    Words { y: 16; width: parent.width; size: 14; text: "Your recovery key" }
                    Words { y: 40; width: parent.width; size: 26; firm: 640; text: Plan.key; font.features: ({ tnum: 1 }) }
                    Words { y: 88; width: parent.width; size: 14; text: "Take a photo of it or write it down. It opens the disk if you forget your password." }
                }
                Item { width: 1; height: 30 }
                Row {
                    id: buttons
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    Pill { id: first; focus: true; lead: true; name: screen.done ? (Plan.key ? "I saved it, restart" : "Restart now") : "Install GlOS"; onUsed: { if (screen.done) Quickshell.execDetached([...Plan.helper, "restart"]); else Plan.at = "steps"; } }
                    Pill { name: screen.done ? "Restart later" : "Try without installing"; onUsed: Qt.quit() }
                }
            }
        }
        LensGlass {
            visible: Machine.hasBattery
            x: parent.width - 24 - width; y: parent.height - 24 - height
            width: 104; height: 40
            view: picture; room: Qt.vector2d(all.width, all.height); at: Qt.vector2d(x, y)
            glass: Look.glass; night: Look.night
            rim: 19; pull: Qt.vector4d(-34, -44, -34, -44)
            Words { anchors.centerIn: parent; size: 14; firm: 650; text: Machine.charge + "%" }
        }
    }
}
