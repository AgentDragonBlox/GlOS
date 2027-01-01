import QtQuick

// The round blue button that goes back, in the top left of every app.
Press {
    id: button
    width: 34; height: 34
    property string path: "M12 6L6 12l6 6M6 12h13"
    property real thick: 2.2
    property real size: 24
    name: "Back"
    Slab {
        anchors.fill: parent
        glossy: true
        high: button.lit ? "#a9e6ff" : "#8fdcfb"; upper: button.lit ? "#46a6ec" : "#2f97e4"; lower: button.pressed ? "#0d66b2" : button.lit ? "#1c84da" : "#1277cd"; base: button.lit ? "#6accf8" : "#4fbdf3"
        lit: Qt.vector3d(1, 1, 1)
        ring: Qt.vector2d(0.8, 0.4)
        drop: Qt.vector3d(2, 6, 0.36)
    }
    Rectangle { visible: button.activeFocus; anchors { fill: parent; margins: -1.5 } radius: height / 2; color: "transparent"; border { width: 2; color: "white" } } // the keyboard is here
    Glyph { anchors { centerIn: parent; horizontalCenterOffset: -0.5 } size: button.size; thick: button.thick; path: button.path }
}
