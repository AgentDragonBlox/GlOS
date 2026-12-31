import GlOS
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

// The start menu: apps on their own panel, places beside it.
MenuWindow {
    id: menu

    property bool allApps: false
    property string asking: "" // "", "more" or "off"
    property var about: null // the app that was right-clicked: { app, y }

    name: "start"
    visible: Desk.open === name || Desk.carrying
    grabs: [menu, Desk.search, ...Desk.bars]
    anchors { left: true; bottom: true }
    margins.bottom: 51 + Desk.rise
    // While it only holds the keyboard for search it is one dot, so no glass of it stays behind.
    implicitWidth: Desk.carrying ? 1 : 486; implicitHeight: Desk.carrying ? 1 : 525
    firstFocus: keys
    onVisibleChanged: { allApps = false; asking = ""; about = null; keys.focus = true }

    // Typing goes straight to search.
    readonly property Region nowhere: Region {}
    mask: Desk.open === name ? overBar : nowhere
    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) menu.about ? menu.about = null : menu.asking ? menu.asking = "" : menu.allApps ? menu.allApps = false : Desk.close();
            else if (event.text.trim() && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                Desk.carrying = true;
                carrier.text = event.text;
                carrier.forceActiveFocus();
                Desk.find(event.text);
            }
            else return;
            event.accepted = true;
        }
    }
    TextInput {
        id: carrier
        y: 600
        width: 300
        function tell(): void { if (Desk.carrying) Desk.line = { text: text, anchor: !selectedText ? cursorPosition : cursorPosition === selectionStart ? selectionEnd : selectionStart, at: cursorPosition } }
        onTextChanged: tell()
        onCursorPositionChanged: tell()
        onSelectedTextChanged: tell()
        Keys.onUpPressed: Desk.pressed(Qt.Key_Up)
        Keys.onDownPressed: Desk.pressed(Qt.Key_Down)
        Keys.onReturnPressed: Desk.pressed(Qt.Key_Return)
        Keys.onEnterPressed: Desk.pressed(Qt.Key_Return)
        Keys.onEscapePressed: text.trim() ? text = "" : Desk.close()
        Connections {
            target: Desk
            function onEdited(line) {
                if (carrier.text !== line.text) carrier.text = line.text;
                carrier.select(line.anchor, line.at);
            }
        }
    }

    Item {
        id: sheet
        x: 24; y: 40
        visible: !Desk.carrying
        width: 424; height: 446

        Sheet { anchors.fill: parent }

        // A card on the menu is glass too, so nothing of the menu is left underneath it.
        Item {
            anchors.fill: parent
            id: face
            readonly property Item card: menu.about ? pinCard : menu.asking ? askCard : null
            layer.enabled: card !== null
            layer.effect: ShaderEffect {
                property vector2d full: Qt.vector2d(width, height)
                property vector4d box: face.card ? Qt.vector4d(face.card.x, face.card.y, face.card.width, face.card.height) : Qt.vector4d(0, 0, 0, 0)
                property real radius: 18
                fragmentShader: "qrc:/glos/cut.frag.qsb"
            }

            Pane {
                id: pane
                x: 8; y: 8
                width: 248; height: 384

                component AppRow: Press {
                    id: row
                    property var app
                    property bool back: false
                    width: 236; height: 41
                    name: app?.name ?? ""
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => { if (mouse.button === Qt.RightButton) ask() }
                    onUsed: if (!asks) Apps.open(app)
                    property bool asks: false
                    property bool finger: false // asked at the press: Qt says of every long press that it was one
                    onPressed: mouse => { finger = mouse.source === Qt.MouseEventSynthesizedByQt; asks = mouse.button === Qt.RightButton }
                    onReleased: Qt.callLater(() => asks = false)
                    pressAndHoldInterval: 500
                    onPressAndHold: mouse => { if (finger) { asks = true; ask(); } else mouse.accepted = false } // a finger has no right button
                    function ask(): void { menu.asking = ""; menu.about = { app: app, y: mapToItem(sheet, 0, height).y } }
                    Chosen { anchors.fill: parent; visible: row.lit }
                    AppPicture { x: 8; anchors.verticalCenter: parent.verticalCenter; size: 32; app: row.app }
                    Words { x: 52; width: parent.width - 60; height: parent.height; lines: 1; elide: Text.ElideRight; text: row.name }
                }

                Item {
                    anchors { fill: parent; margins: 6 }
                    visible: !menu.allApps
                    ListView {
                        id: pinned
                        width: parent.width; height: 331
                        clip: contentHeight > height
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds
                        model: Apps.pins
                        delegate: AppRow { required property var modelData; app: modelData }
                        Rectangle {
                            visible: pinned.contentHeight > pinned.height
                            x: pinned.width - 4; width: 3; radius: 1.5
                            y: pinned.contentY + pinned.visibleArea.yPosition * pinned.height
                            height: pinned.visibleArea.heightRatio * pinned.height
                            color: Qt.rgba(1, 1, 1, 0.5)
                        }
                    }
                    Rule { y: 330; width: parent.width }
                    Press {
                        id: more
                        y: 335
                        width: 236; height: 37
                        name: "All apps"
                        onUsed: { menu.allApps = true; list.positionViewAtBeginning() }
                        Chosen { anchors.fill: parent; visible: more.lit }
                        Glyph { x: 18; anchors.verticalCenter: parent.verticalCenter; size: 12; solid: true; path: Icons.triangle }
                        Words { x: 52; height: parent.height; text: "All apps" }
                    }
                }

                Item {
                    anchors { fill: parent; margins: 6 }
                    visible: menu.allApps
                    ListView {
                        id: list
                        width: parent.width; height: 331
                        clip: true
                        model: menu.allApps ? [...Apps.folders, ...Apps.all] : []
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: AppRow { required property var modelData; app: modelData }
                        // Where you are in the list.
                        Rectangle {
                            visible: list.contentHeight > list.height
                            x: list.width - 4; width: 3; radius: 1.5
                            y: list.contentY + list.visibleArea.yPosition * list.height
                            height: list.visibleArea.heightRatio * list.height
                            color: Qt.rgba(1, 1, 1, 0.5)
                        }
                    }
                    Rule { y: 330; width: parent.width }
                    Press {
                        id: back
                        y: 335
                        width: 236; height: 37
                        name: "Back"
                        onUsed: menu.allApps = false
                        Chosen { anchors.fill: parent; visible: back.lit }
                        Glyph { x: 18; anchors.verticalCenter: parent.verticalCenter; size: 12; solid: true; rotation: 180; path: Icons.triangle }
                        Words { x: 52; height: parent.height; text: "Back" }
                    }
                }
            }

            Press {
                id: search
                x: 8; y: parent.height - 46
                width: 248; height: 38
                name: "Search apps and files"
                cursorShape: Qt.IBeamCursor
                onUsed: Desk.find("")
                Slab { anchors.fill: parent; high: Qt.rgba(1, 1, 1, search.lit ? 0.26 : 0.16); lit: Qt.vector3d(1, 0.7, 0.6); ring: Qt.vector2d(0.8, 0.26) }
                Words { x: 18; height: parent.height; opacity: 0.9; text: search.name; weight: Font.Normal }
                Glyph { x: parent.width - 30; y: 11; path: Icons.lens; thick: 2.4 }
            }

            Column {
                x: 264; y: 48
                width: 152
                Repeater {
                    model: [
                        { name: Machine.person, does: () => Apps.settings("Accounts") },
                        { name: "Documents", path: "Documents" }, { name: "Pictures", path: "Pictures" }, { name: "Music", path: "Music", last: true },
                        { name: "Steam", does: () => Apps.steamHere ? Apps.open(Apps.named("Steam")) : Apps.settings("Apps") }, { name: "This computer", path: "", last: true },
                        { name: "Settings", does: () => Apps.open(Apps.named("Settings")) }, { name: "Help", does: () => Apps.settings("Help") }
                    ]
                    Column {
                        id: place
                        required property var modelData
                        Press {
                            id: link
                            width: 152; height: 37
                            name: place.modelData.name
                            onUsed: place.modelData.does ? place.modelData.does() : Apps.openPath(Quickshell.env("HOME") + "/" + place.modelData.path, true)
                            Slab {
                                anchors.fill: parent
                                visible: link.lit
                                radius: 13
                                high: Qt.rgba(1, 1, 1, link.pressed ? 0.08 : 0.13)
                                spot: Qt.vector4d(24, height / 2, 110, 46); spotHue: Qt.rgba(150 / 255, 215 / 255, 1, 0.4)
                                lit: Qt.vector3d(1, 0.6, 0.5); ring: Qt.vector2d(0.8, 0.16)
                            }
                            Words { x: 14; width: 130; height: parent.height; text: link.name; elide: Text.ElideRight }
                        }
                        Rule { visible: place.modelData.last ?? false; width: 152 }
                    }
                }
            }

            Slab {
                id: power
                x: 264; y: parent.height - 46
                width: 152; height: 38
                high: Look.blue ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.10)
                lit: Qt.vector3d(1, 0.7, 0.60); ring: Qt.vector2d(0.8, 0.22)
                Press {
                    id: off
                    width: 113; height: parent.height
                    name: "Shut down"
                    // Straight away when nothing is open; otherwise ask, so no work is lost to a slip.
                    onUsed: Windows.all.length ? menu.asking = menu.asking === "off" ? "" : "off" : Desk.power("off")
                    Rectangle { anchors { fill: parent; margins: 1 } visible: off.lit; topLeftRadius: 18; bottomLeftRadius: 18; color: Qt.rgba(1, 1, 1, off.pressed ? 0.10 : 0.18) }
                    Words { x: 18; height: parent.height; text: "Shut down" }
                }
                Rectangle { x: 113; y: 10; width: 1; height: 18; color: Qt.rgba(1, 1, 1, 0.28) }
                Press {
                    id: options
                    x: 114
                    width: 38; height: parent.height
                    name: "More power options"
                    onUsed: menu.asking = menu.asking === "more" ? "" : "more"
                    Rectangle { anchors { fill: parent; margins: 1 } visible: options.lit; topRightRadius: 18; bottomRightRadius: 18; color: Qt.rgba(1, 1, 1, options.pressed ? 0.10 : 0.18) }
                    Glyph { x: 14; y: 14; size: 10; solid: true; path: Icons.triangle; rotation: menu.asking === "more" ? -90 : 0 }
                }
            }
        }

        ClippingRectangle {
            x: 308; y: -26
            width: 64; height: 64; radius: 19
            color: "transparent"
            RectangularShadow { parent: sheet; z: -1; x: 308; y: -26; width: 64; height: 64; radius: 19; blur: 14; offset.y: 5; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.35) }
            Image { anchors.fill: parent; source: Machine.face; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(64 * Screen.devicePixelRatio, 64 * Screen.devicePixelRatio) }
        }

        // A right click on an app: where it is pinned.
        MouseArea { anchors.fill: parent; visible: menu.about !== null; z: 1; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: menu.about = null }
        Sheet {
            id: pinCard
            z: 2
            visible: menu.about !== null
            x: 60; width: 232
            height: pinning.height + 12
            y: Math.min((menu.about?.y ?? 0) - 4, sheet.height - height - 12)
            radius: 18
            Column {
                id: pinning
                x: 6; y: 6
                width: parent.width - 12
                Repeater {
                    model: !menu.about ? [] : (menu.about.folders ? Apps.folderRows(menu.about.app) : Apps.pinRows(menu.about.app)).map(r => Object.assign({}, r, { go: () => { menu.about = r.folders ? Object.assign({}, menu.about, { folders: true }) : null; r.pin?.(); } }))
                    Press {
                        id: pinRow
                        required property var modelData
                        width: pinning.width; height: 37
                        name: modelData.name
                        onUsed: modelData.go()
                        Chosen { anchors.fill: parent; visible: pinRow.lit; radius: 13 }
                        Glyph { x: 11; anchors.verticalCenter: parent.verticalCenter; size: 17; visible: !pinRow.modelData.app; path: pinRow.modelData.path ?? "" }
                        AppPicture { x: 9; anchors.verticalCenter: parent.verticalCenter; size: 21; visible: !!pinRow.modelData.app; app: pinRow.modelData.app ?? null }
                        Glyph { visible: pinRow.modelData.tick ?? false; x: parent.width - 26; anchors.verticalCenter: parent.verticalCenter; size: 14; thick: 3; path: Icons.tick }
                        Words { x: 38; lines: 1; width: parent.width - 38 - (pinRow.modelData.tick ? 28 : 8); height: parent.height; elide: Text.ElideRight; text: pinRow.name }
                    }
                }
            }
        }

        // What opens above the button: the other ways to stop, or the question.
        MouseArea { anchors.fill: parent; visible: menu.asking !== ""; z: 1; onClicked: menu.asking = "" }
        Sheet {
            id: askCard
            z: 2
            visible: menu.asking !== ""
            x: 200; width: 216
            height: choices.height + 12
            y: power.y - height - 6
            radius: 18
            Column {
                id: choices
                x: 6; y: 6
                width: parent.width - 12
                Item {
                    visible: menu.asking === "off"
                    width: parent.width; height: 58
                    Words { x: 12; y: 6; text: "Shut down now?"; weight: Font.DemiBold }
                    Words { x: 12; y: 28; size: 12.5; text: "Open apps will close."; weight: Font.Normal }
                }
                Repeater {
                    model: menu.asking === "off" ? [["Shut down", "off"], ["Keep working", ""]] : [["Lock", "lock"], ["Sleep", "sleep"], ["Restart", "restart"], ["Sign out", "out"]]
                    Press {
                        id: choice
                        required property var modelData
                        width: choices.width; height: 37
                        name: modelData[0]
                        onUsed: modelData[1] ? Desk.power(modelData[1]) : menu.asking = ""
                        Chosen { anchors.fill: parent; visible: choice.lit; radius: 13 }
                        Words { x: 12; height: parent.height; text: choice.name }
                    }
                }
            }
        }
    }
}
