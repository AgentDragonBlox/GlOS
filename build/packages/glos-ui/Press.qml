import QtQuick

// Anything that can be pressed: with the mouse, or with Tab and Enter.
MouseArea {
    id: press

    property string name
    readonly property bool lit: containsMouse || activeFocus
    signal used

    hoverEnabled: true
    // A mouse area that is switched off still hears the keyboard, unless it is told not to.
    activeFocusOnTab: enabled
    Keys.enabled: enabled
    Accessible.role: Accessible.Button
    Accessible.name: name
    Accessible.onPressAction: if (enabled) used()
    onClicked: used()
    Keys.onReturnPressed: used()
    Keys.onEnterPressed: used()
    Keys.onSpacePressed: used()
}
