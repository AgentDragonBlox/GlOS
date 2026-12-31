import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// The surface of a menu. It closes at a click anywhere else, or with Esc.
PanelWindow {
    id: menu

    property string name
    property rect sheet // where the sheet of glass lies in it
    property Item firstFocus
    // For the menus that stand on the taskbar: the shadow below the glass reaches over the bar, and clicks there are for the bar.
    readonly property Region overBar: Region { width: menu.width; height: menu.height - 39 }

    visible: Desk.open === name
    screen: Desk.here
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: Desk.layer
    WlrLayershell.namespace: "glos-" + name
    property list<QtObject> grabs: [menu, ...Desk.bars] // where clicks do not close it
    // Search leaves the keyboard to the start menu when typing began there.
    readonly property bool led: name === "find" && Desk.carrying
    WlrLayershell.keyboardFocus: led ? WlrKeyboardFocus.None : WlrKeyboardFocus.OnDemand

    HyprlandFocusGrab {
        windows: menu.grabs
        active: menu.visible && !menu.led
        onCleared: if (Desk.open === menu.name || Desk.carrying) Desk.drop()
    }
    onVisibleChanged: if (visible) firstFocus?.forceActiveFocus()
}
