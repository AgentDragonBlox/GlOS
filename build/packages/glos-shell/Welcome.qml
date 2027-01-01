import GlOS
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Widgets

// The sign-in screen and the lock screen: the time, who you are, a password, and glass bent over the wallpaper.
// Nothing else is ever behind it, so the glass is drawn here.
FocusScope {
    id: welcome

    property var people: [] // { login, name, face, wall, glass, night, open, length }
    property int who: 0
    readonly property var person: people[who] ?? { login: "", name: "", face: "", wall: "", glass: "clear", night: false }
    property bool busy: false
    property bool asks: false // it said that there is no password, but there is one
    readonly property bool open: person.open === true && !asks // nothing to type, so there is only the arrow
    property string wrong: "" // why it did not work
    property bool music: false // whose music it is, is known only on the lock screen
    readonly property bool night: person.night
    readonly property string glass: person.glass
    property bool caps: false
    property bool choosing: false
    property bool finger: false // it waits for a finger as well
    property string hint: "" // what the reader says
    property bool typing: false // the keyboard on the screen is open
    readonly property real keysTop: height - 12 - board.height
    // When as much is typed as the password is long, it is tried without Enter. Meanwhile one can type on, and then nothing is said.
    // A password that was made longer somewhere else would never be finished that way, so after five in a row it waits for Enter.
    readonly property int length: strikes < 5 ? person.length ?? 0 : 0
    property int strikes: 0
    property string tried: "" // what is being tried that way
    property bool again: false // Enter was pressed meanwhile
    readonly property bool strays: tried !== "" && word.text !== tried
    signal entered(string word)
    signal chosen(int index)
    signal power(string what)

    function refuse(why: string): void {
        if (tried !== "") {
            const moved = strays, next = again;
            tried = ""; again = false;
            strikes++;
            if (moved && !/^Too/.test(why)) { if (next) resend.restart(); return; }
        }
        wrong = open ? "Type your password" : why; asks = true; busy = false; word.text = ""; word.forceActiveFocus(); shake.restart();
    }
    Timer { id: resend; interval: 300; onTriggered: welcome.send() } // greetd needs a moment after a try
    Timer { id: pause; interval: 120; onTriggered: if (word.text.length === welcome.length && !welcome.busy && welcome.tried === "" && !welcome.open && welcome.person.login !== "") { welcome.wrong = ""; welcome.tried = word.text; welcome.entered(word.text); } }
    function send(): void { pause.stop(); if (tried !== "") again = true; else if (!busy && person.login !== "") { wrong = ""; busy = true; entered(open ? "" : word.text); } }
    Connections { target: Fold; function onFoldedChanged() { welcome.typing = Fold.folded && !welcome.open } }
    onOpenChanged: typing = Fold.folded && !open
    property string whose
    onPersonChanged: { if (whose !== person.login) { whose = person.login; asks = word.shown = again = false; wrong = tried = ""; strikes = 0; } word.text = ""; word.forceActiveFocus(); }
    Component.onCompleted: { typing = Fold.folded && !open; word.forceActiveFocus(); }

    component Words: Text { // white on a picture looks thinner than it is, so everything is a touch firmer
        property int firm: 570
        property real size: 15
        color: "white"
        textFormat: Text.PlainText
        font { family: "Inter Variable"; pointSize: size * 0.75; variableAxes: ({ wght: firm, opsz: Math.max(14, Math.min(32, size)) }) }
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 32 / 255, 80 / 255, 1); shadowOpacity: 0.72; shadowBlur: 0.45; blurMax: 24; shadowVerticalOffset: 1 }
    }
    component Portrait: Item { // somebody's picture in a white frame
        id: portrait
        property string face
        Image { visible: !own.visible; anchors.fill: parent; source: "icons/pic-you.png"; sourceSize: Qt.size(256, 256); mipmap: true }
        Rectangle {
            id: own
            visible: portrait.face !== "" && photo.status === Image.Ready
            anchors.fill: parent
            radius: width * 0.297
            gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.95) } GradientStop { position: 1; color: "#dcedfa" } }
            ClippingRectangle {
                anchors { fill: parent; margins: portrait.width * 0.078 }
                radius: portrait.width * 0.22
                color: "transparent"
                Image { id: photo; anchors.fill: parent; source: portrait.face; sourceSize: Qt.size(256, 256); fillMode: Image.PreserveAspectCrop; mipmap: true }
            }
        }
    }
    component Lens: LensGlass {
        view: picture
        room: Qt.vector2d(welcome.width, welcome.height)
        glass: welcome.glass
        night: welcome.night
    }

    Item {
        id: wall
        anchors.fill: parent
        Rectangle { anchors.fill: parent; color: "black" }
        Image { anchors.fill: parent; source: welcome.person.wall || (welcome.night ? "night.jpg" : "day.jpg"); fillMode: Image.PreserveAspectCrop; asynchronous: false }
    }
    ShaderEffectSource { id: picture; sourceItem: wall; visible: false }
    MouseArea { anchors.fill: parent; onClicked: { welcome.choosing = welcome.typing = false; word.forceActiveFocus(); } }

    SystemClock { id: clock; enabled: When.ticking; precision: SystemClock.Minutes }
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 92 / 810)
        spacing: 4
        Words { anchors.horizontalCenter: parent.horizontalCenter; size: 18; text: Qt.formatDate(clock.date, "dddd d MMMM") }
        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 136
            verticalAlignment: Text.AlignVCenter
            firm: 320
            size: 136
            font.letterSpacing: -6
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 40 / 255, 110 / 255, 1); shadowOpacity: 0.55; shadowBlur: 1; blurMax: 28; shadowVerticalOffset: 2 }
            text: When.bare(clock.date)
        }
    }

    Item {
        id: middle
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(Math.min(parent.height * 353 / 810, welcome.typing ? welcome.keysTop - 248 : 9999))
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        width: 268; height: 202

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 104; height: 104
            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 24 / 255, 70 / 255, 1); shadowOpacity: 0.3; shadowBlur: 0.5; blurMax: 20; shadowVerticalOffset: 4 }
            Portrait { anchors.fill: parent; face: welcome.person.face }
        }
        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 116; height: 28
            verticalAlignment: Text.AlignVCenter
            width: Math.min(implicitWidth, 420); elide: Text.ElideRight
            firm: 650
            size: 22
            text: welcome.person.name
        }
        Lens {
            id: field
            x: (parent.width - width) / 2; y: 158
            width: welcome.open ? 44 : 268; height: 44
            well: true
            soft: 1.9; rim: 22
            pull: Qt.vector4d(-28.5, 26, 22, 26)
            at: Qt.vector2d(middle.x + x, middle.y + y)
            SequentialAnimation {
                id: shake
                NumberAnimation { target: field; property: "x"; to: -11; duration: 55; easing.type: Easing.OutQuad }
                NumberAnimation { target: field; property: "x"; to: 9; duration: 80 }
                NumberAnimation { target: field; property: "x"; to: -6; duration: 80 }
                NumberAnimation { target: field; property: "x"; to: 4; duration: 80 }
                NumberAnimation { target: field; property: "x"; to: 0; duration: 80; easing.type: Easing.OutQuad }
            }
            Words { visible: word.text === "" && !welcome.open; x: 20; height: parent.height; verticalAlignment: Text.AlignVCenter; text: "Password" }
            TextInput {
                id: word
                anchors { fill: parent; leftMargin: 20; rightMargin: eye.visible ? 80 : 50 }
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                focus: true
                enabled: !welcome.busy
                opacity: welcome.open ? 0 : 1 // it still hears Enter
                property bool shown: false
                property int had: 0
                onTextEdited: if (welcome.open) text = ""
                onTextChanged: { if (text.length > had && text.length === welcome.length) pause.restart(); else pause.stop(); had = text.length; }
                color: "white"
                selectionColor: Qt.rgba(1, 1, 1, 0.35)
                font { family: "Inter Variable"; pointSize: 12; weight: Font.Medium; letterSpacing: 2 }
                echoMode: shown ? TextInput.Normal : TextInput.Password
                passwordCharacter: "\u2022"
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                maximumLength: 256
                Accessible.name: "Password"
                onAccepted: welcome.send()
                TapHandler { onTapped: if (Fold.folded && !welcome.open) welcome.typing = true }
                onEnabledChanged: if (enabled) forceActiveFocus()
                Keys.onEscapePressed: { text = ""; welcome.choosing = false; }
                Keys.onPressed: event => {
                    const c = event.text;
                    if (c.length === 1 && c.toLowerCase() !== c.toUpperCase()) welcome.caps = (c === c.toUpperCase()) !== ((event.modifiers & Qt.ShiftModifier) !== 0);
                    else if (event.key === Qt.Key_CapsLock) welcome.caps = false;
                }
            }
            Press {
                id: eye
                visible: word.text !== "" && !welcome.open
                activeFocusOnTab: false
                x: parent.width - 73; y: 7
                width: 30; height: 30
                name: word.shown ? "Hide the password" : "Show the password"
                onUsed: word.shown = !word.shown
                Rectangle { anchors.fill: parent; radius: 15; color: Qt.rgba(1, 1, 1, eye.lit ? 0.2 : 0) }
                Glyph { anchors.centerIn: parent; size: 19; opacity: word.shown ? 1 : 0.75; path: Icons.eye }
            }
            Press {
                id: go
                x: parent.width - 39; y: 5
                width: 34; height: 34
                name: "Sign in"
                onUsed: welcome.send()
                opacity: welcome.busy ? 0.55 : 1
                Slab {
                    anchors.fill: parent
                    glossy: true
                    high: go.lit ? "#b4eeff" : "#9fe9ff"; upper: go.lit ? "#3dabf2" : "#2f9fe8"; lower: go.lit ? "#1f86dd" : "#1579cf"; base: go.lit ? "#6dd3fb" : "#58c8f7"
                    lit: Qt.vector3d(1, 1, 0.9)
                    drop: Qt.vector3d(1, 4, 0.4)
                }
                Rectangle { anchors { fill: parent; margins: -2 } radius: width / 2; color: "transparent"; border { width: 3; color: "white" } visible: go.activeFocus }
                Shape {
                    anchors.centerIn: parent
                    width: 15; height: 13
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { strokeColor: "white"; strokeWidth: 2.2; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; scale: Qt.size(15 / 18, 13 / 16); PathSvg { path: "M10 2l6 6-6 6M16 8H2" } }
                }
            }
        }
        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 212
            size: 14
            text: welcome.wrong || (welcome.caps && !welcome.open ? "Caps Lock is on" : welcome.busy ? "" : welcome.hint || (welcome.finger ? "Or touch the fingerprint reader" : ""))
            visible: text !== ""
        }
    }

    // Everyone else who uses this computer.
    Row {
        visible: welcome.people.length > 1 && !welcome.typing
        anchors.horizontalCenter: parent.horizontalCenter
        y: middle.y + 256
        spacing: 26
        Repeater {
            model: welcome.people
            Press {
                id: other
                required property var modelData
                required property int index
                visible: index !== welcome.who
                width: 76; height: 76
                name: modelData.name
                onUsed: if (!welcome.busy) welcome.chosen(index)
                opacity: lit ? 1 : 0.82
                scale: lit ? 1.05 : 1
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Portrait { anchors.horizontalCenter: parent.horizontalCenter; width: 48; height: 48; face: other.modelData.face }
                Words { anchors.horizontalCenter: parent.horizontalCenter; y: 54; width: Math.min(implicitWidth, 96); elide: Text.ElideRight; size: 13; text: other.name }
            }
        }
    }

    // ---- Bottom left: what is playing. Bottom right: the battery, and turning the computer off.
    Lens {
        id: song
        readonly property var player: welcome.music ? Mpris.players.values.find(p => p.isPlaying) ?? null : null
        visible: player !== null && !welcome.typing
        x: 24; y: parent.height - 24 - height
        width: 324; height: 92
        radius: 28; rim: 40
        pull: Qt.vector4d(-72, -84, -72, -84)
        at: Qt.vector2d(x, y)
        ClippingRectangle {
            x: 14; y: 14
            width: 64; height: 64
            radius: 16
            Rectangle { anchors.fill: parent; color: "#0e6fd0" }
            Rectangle { x: 12; y: 18; width: 40; height: 40; radius: 20; color: "#5fe3c0" }
            Shape { anchors.fill: parent; ShapePath { strokeWidth: -1; fillColor: Qt.rgba(1, 1, 1, 0.45); PathSvg { path: "M0 30C18 14 40 46 64 22V0H0z" } } }
            Image { anchors.fill: parent; source: song.player?.trackArtUrl ?? ""; sourceSize: Qt.size(128, 128); fillMode: Image.PreserveAspectCrop; asynchronous: true }
        }
        Column {
            x: 92; anchors.verticalCenter: parent.verticalCenter
            width: 218
            Words { width: parent.width; elide: Text.ElideRight; firm: 650; size: 14; text: song.player ? song.player.trackTitle || song.player.identity : "" }
            Words { width: parent.width; elide: Text.ElideRight; firm: 500; size: 13; text: song.player ? song.player.trackArtist || song.player.identity : "" }
        }
    }
    Lens {
        id: bat
        readonly property var cell: UPower.displayDevice
        readonly property int charge: Math.round((cell?.percentage ?? 0) * 100)
        visible: !welcome.typing && cell?.isPresent && cell?.isLaptopBattery || false
        x: parent.width - 24 - width; y: parent.height - 24 - height
        width: 104; height: 40
        rim: 19
        pull: Qt.vector4d(-34, -44, -34, -44)
        at: Qt.vector2d(x, y)
        Row {
            anchors.centerIn: parent
            spacing: 9
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 27; height: 14
                Rectangle { width: 23; height: 14; radius: 4; color: "transparent"; border { width: 1.8; color: "white" } }
                Rectangle { x: 3.5; y: 3.5; width: Math.max(2, 16 * bat.charge / 100); height: 7; radius: 1.8; color: "white" }
                Rectangle { x: 24.5; y: 5; width: 2.2; height: 4; radius: 1; color: "white" }
            }
            Words { anchors.verticalCenter: parent.verticalCenter; firm: 650; size: 14; text: bat.charge + "%" }
        }
    }
    Lens {
        id: off
        visible: !welcome.typing
        x: (bat.visible ? bat.x - 12 : parent.width - 24) - width; y: parent.height - 24 - height
        width: 40; height: 40
        rim: 19
        pull: Qt.vector4d(-34, -34, -34, -34)
        at: Qt.vector2d(x, y)
        Press {
            id: turn
            anchors.fill: parent
            name: "Turn off or restart"
            onUsed: welcome.choosing = !welcome.choosing
            Rectangle { anchors.fill: parent; radius: 20; color: Qt.rgba(1, 1, 1, turn.lit || welcome.choosing ? 0.16 : 0); Behavior on color { ColorAnimation { duration: 140 } } }
            Glyph { anchors.centerIn: parent; size: 18; path: "M12 3v8M7.200 6.200a7.800 7.800 0 1 0 9.600 0" }
        }
    }
    // ---- The keyboard on the screen, for a laptop that is folded back or has a touchscreen.
    Lens {
        id: call
        visible: (Fold.touch || Fold.handy) && !welcome.typing && !welcome.open
        x: off.x - 12 - width; y: off.y
        width: 40; height: 40
        rim: 19
        pull: Qt.vector4d(-34, -34, -34, -34)
        at: Qt.vector2d(x, y)
        Press {
            id: calls
            anchors.fill: parent
            name: "Keyboard on the screen"
            onUsed: { welcome.choosing = false; welcome.typing = true; word.forceActiveFocus(); }
            Rectangle { anchors.fill: parent; radius: 20; color: Qt.rgba(1, 1, 1, calls.lit ? 0.16 : 0); Behavior on color { ColorAnimation { duration: 140 } } }
            Glyph { anchors.centerIn: parent; size: 20; path: "M2.500 6h19v12h-19zM8 14.500h8M6.500 10h.01M10.200 10h.01M13.800 10h.01M17.500 10h.01" }
        }
    }
    Typist { id: typist; layout: welcome.person.keys || "us" }
    Lens {
        id: board
        visible: welcome.typing
        anchors.horizontalCenter: parent.horizontalCenter
        y: welcome.keysTop
        width: Fold.wide(parent.width, pad.grow); height: pad.implicitHeight + 24
        radius: 28; rim: 40
        soft: 7
        pull: Qt.vector4d(-72, -84, -72, -84)
        at: Qt.vector2d(x, y)
        KeysPad {
            id: pad
            x: 12; y: 12
            width: parent.width - 24
            plain: true
            grow: Fold.grow(welcome.width, Math.min(welcome.height * 0.4, welcome.height * 718 / 810 - 455)) // below the clock and the person
            letters: typist.rows
            onVisibleChanged: if (visible) fresh()
            onWrote: character => { word.insert(word.cursorPosition, character); word.forceActiveFocus(); }
            onPressed: key => { if (key === 28) welcome.send(); else if (key === 57) word.insert(word.cursorPosition, " "); else if (key === 14) { if (word.selectedText) word.remove(word.selectionStart, word.selectionEnd); else if (word.cursorPosition > 0) word.remove(word.cursorPosition - 1, word.cursorPosition); } }
            onAway: welcome.typing = false
        }
    }
    Lens {
        id: list
        visible: opacity > 0
        opacity: welcome.choosing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        x: parent.width - 24 - width; y: off.y - 12 - height
        width: 164; height: 3 * 38 + 12
        radius: 22; rim: 26
        pull: Qt.vector4d(-40, -40, -40, -40)
        at: Qt.vector2d(x, y)
        Column {
            x: 6; y: 6
            width: parent.width - 12
            Repeater {
                model: [["Sleep", "sleep"], ["Restart", "restart"], ["Shut down", "off"]]
                Press {
                    id: way
                    required property var modelData
                    width: parent.width; height: 38
                    name: modelData[0]
                    onUsed: { welcome.choosing = false; welcome.power(modelData[1]); }
                    Rectangle { anchors.fill: parent; radius: 16; color: Qt.rgba(1, 1, 1, way.lit ? 0.18 : 0) }
                    Words { x: 14; height: parent.height; verticalAlignment: Text.AlignVCenter; size: 14; text: way.name }
                }
            }
        }
    }
}
