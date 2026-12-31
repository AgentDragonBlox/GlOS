import QtQuick

// The time in figures of thick glass that bend the picture behind them. 324 by 110, plus its shadow.
// When a figure changes, the old one flows into the new.
Item {
    id: digits

    property int hours
    property int minutes
    property url picture // what lies behind, filling 'screen'
    property size screen
    property point at // where this lies on that
    property real zoom: 1
    readonly property var shown: [Math.floor(hours / 10), hours % 10, Math.floor(minutes / 10), minutes % 10]
    readonly property bool dark: Look.black || Look.night

    width: 324; height: 110
    Accessible.role: Accessible.StaticText
    Accessible.name: "" + shown[0] + shown[1] + ":" + shown[2] + shown[3]

    property vector4d was: Qt.vector4d(...shown)
    property vector4d now: was
    property vector4d turn: Qt.vector4d(0, 0, 0, 0)
    property real step: 0
    Component.onCompleted: { was = Qt.vector4d(...shown); now = was }
    onShownChanged: {
        const next = Qt.vector4d(...shown);
        if (next === now || !flow) return;
        flow.stop();
        was = now; now = next;
        flow.start();
    }
    // The last one starts, the others follow it.
    function part(n: int, a: real, b: real): real { return a === b ? 0 : ease(Math.max(0, Math.min(1, step - (3 - n) * 0.14))) }
    function ease(t: real): real { return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2 }
    onStepChanged: turn = Qt.vector4d(part(0, was.x, now.x), part(1, was.y, now.y), part(2, was.z, now.z), part(3, was.w, now.w))
    NumberAnimation {
        id: flow
        target: digits; property: "step"
        from: 0; to: 1.42; duration: 1500
        onFinished: { digits.was = digits.now; digits.step = 0 }
    }

    Image {
        id: view
        visible: false
        source: digits.picture
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.round(digits.screen.width * Screen.devicePixelRatio), Math.round(digits.screen.height * Screen.devicePixelRatio))
        retainWhileLoading: true
        // As large as it has to be to fill the screen.
        readonly property real grown: implicitWidth ? Math.max(digits.screen.width / implicitWidth, digits.screen.height / implicitHeight) : 1
        readonly property vector2d room: Qt.vector2d(implicitWidth * grown, implicitHeight * grown)
    }
    Image { id: figures; visible: false; source: "qrc:/glos/digits.png" }
    ShaderEffect {
        visible: view.implicitWidth > 0
        anchors { fill: parent; margins: -22 }
        property var src: view
        property var shapes: figures
        property vector2d full: Qt.vector2d(width, height)
        property vector2d free: Qt.vector2d(22, 22)
        property vector2d room: view.room
        property vector2d at: Qt.vector2d(digits.at.x + (view.room.x - digits.screen.width) / 2, digits.at.y + (view.room.y - digits.screen.height) / 2)
        property real zoom: digits.zoom
        property vector4d was: digits.was
        property vector4d now: digits.now
        property vector4d turn: digits.turn
        property vector3d grade: Look.black ? Qt.vector3d(0.5, Look.night ? 0.8 : 0.5, 30) : Look.blue ? Qt.vector3d(1.7, Look.night ? 1.15 : 0.92, 30) : Qt.vector3d(1.35, Look.night ? 1.25 : 1.04, 30)
        property color tint: Look.black ? Qt.rgba(8 / 255, 10 / 255, 14 / 255, Look.cover(0.14, 0.40)) : Look.blue ? Qt.rgba(20 / 255, 120 / 255, 230 / 255, Look.cover(0.18, 0.40)) : Qt.rgba(1, 1, 1, Look.cover(Look.night ? 0.02 : 0.08, 0.30))
        property vector4d light: Qt.vector4d(1, digits.dark ? 0.62 : 0.8, digits.dark ? 0.26 : 0.38, 0.55)
        property color shade: Qt.rgba(0, 24 / 255, 70 / 255, Look.night ? 0.42 : 0.34)
        fragmentShader: "qrc:/glos/digits.frag.qsb"
    }
}
