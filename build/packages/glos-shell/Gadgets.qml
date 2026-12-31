import GlOS
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// The gadgets on the desktop: clock, weather, calendar and music. Each is a piece of glass of its own,
// under every window. Shelf knows which are there; none at first.
Scope {
    id: gadgets

    readonly property color ink: Look.dim ? "#f4faff" : "#04203a"

    component Gadget: PanelWindow {
        id: surface
        required property string name
        readonly property var about: Shelf.about(name) ?? Shelf.own.find(k => k.kind === "weather") // for the moment in which it goes
        readonly property var now: Shelf.now(name)
        // From the size the surface really has by now, so the contents and the glass grow together.
        readonly property rect box: Qt.rect(about.room[3], about.room[0], Math.max(1, width - about.room[1] - about.room[3]), Math.max(1, height - about.room[0] - about.room[2]))
        property real fromRight: now?.right ?? 0
        property real fromTop: now?.top ?? 0
        readonly property bool glides: Shelf.gliding.includes(name)
        Behavior on fromRight { enabled: surface.glides; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on fromTop { enabled: surface.glides; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        readonly property real scaled: box.width / about.wide
        readonly property real rested: Shelf.list.find(g => g.kind === name)?.size ?? 1 // once it is let go, for loading pictures
        readonly property real round: name === "clock" ? box.width / 2 : about.round
        readonly property bool over: Shelf.over === name || onButtons.hovered
        property rect buttons // the part that takes the mouse itself. The rest is left to GadgetHands, on the wallpaper.
        default property alias contents: inner.data

        property bool aside: false // something else stands in its place
        visible: Desk.there && now !== null && !aside
        screen: Desk.home
        color: "transparent"
        anchors { left: now?.left ?? false; right: !(now?.left ?? false); top: true }
        margins { left: now?.left ? Math.round(Shelf.wide - fromRight - now.width) : 0; right: now?.left ? 0 : Math.round(fromRight); top: Math.round(fromTop) }
        implicitWidth: now?.width ?? 1; implicitHeight: now?.height ?? 1
        exclusionMode: ExclusionMode.Ignore
        mask: Region {
            x: surface.box.x + surface.buttons.x * surface.scaled; y: surface.box.y + surface.buttons.y * surface.scaled
            width: surface.buttons.width * surface.scaled; height: surface.buttons.height * surface.scaled
        }
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "glos-gadget-" + (name.startsWith("folder-") ? "folder" : name)

        property bool bare: false // it brings glass of its own
        property alias glass: glass
        GadgetGlass { id: glass; visible: !surface.bare; x: surface.box.x; y: surface.box.y; width: surface.box.width; height: surface.box.height; radius: surface.round }
        // Drawn at its own size and enlarged as a whole, so a larger gadget looks the same.
        Item { id: inner; x: surface.box.x; y: surface.box.y; width: surface.about.wide; height: surface.about.high; scale: surface.scaled; transformOrigin: Item.TopLeft; HoverHandler { id: onButtons } }

        // Under the pointer: a corner to pull, and a cross to put the gadget away.
        Item {
            id: ends
            readonly property real dip: surface.round * 0.293
            readonly property bool onRight: surface.now?.left ?? false
            x: surface.box.x; y: surface.box.y; width: surface.box.width; height: surface.box.height
            opacity: surface.over && !town.visible ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.alpha(gadgets.ink, Shelf.part === "corner" ? 0.95 : 0.5); strokeWidth: 3.5; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ends.onRight ? ends.width - surface.round : surface.round
                        centerY: ends.height - surface.round
                        radiusX: surface.round - 6; radiusY: radiusX
                        // The same length on a round clock and on a small corner.
                        readonly property real turn: Math.min(62, 1500 / radiusX)
                        startAngle: (ends.onRight ? 45 : 135) - turn / 2
                        sweepAngle: turn
                    }
                }
            }
            Slab {
                x: ends.width - ends.dip - 11; y: ends.dip - 11
                width: 22; height: 22
                high: Look.dim ? Qt.rgba(62 / 255, 70 / 255, 80 / 255, Shelf.part === "close" ? 1 : 0.92) : Qt.rgba(1, 1, 1, Shelf.part === "close" ? 1 : 0.86)
                lit: Qt.vector3d(1, 0.6, Look.dim ? 0.4 : 0.9); ring: Qt.vector2d(0.8, 0.3)
                drop: Qt.vector3d(2, 6, 0.28)
                Glyph { anchors.centerIn: parent; size: 10; thick: 3.4; color: Shelf.part === "close" ? (Look.dim ? "#ff9aa5" : "#c42b1c") : gadgets.ink; path: Icons.cross }
            }
        }
    }
    component Word: Text {
        property real size: 12.5
        color: gadgets.ink
        textFormat: Text.PlainText
        font { family: "Inter Variable"; pointSize: size * 0.75; weight: Font.Medium }
    }

    SystemClock { id: clock; precision: SystemClock.Seconds; enabled: When.ticking && face.backingWindowVisible }
    SystemClock { id: today; enabled: When.ticking; precision: SystemClock.Hours }

    Gadget {
        id: face
        name: "clock"

        Repeater {
            model: 12
            Rectangle {
                required property int index
                readonly property bool large: index % 3 === 0
                x: 77 - width / 2; y: 11 - width / 2
                width: large ? 3 : 1.6; height: (large ? 8 : 6) + width; radius: width / 2
                antialiasing: true
                color: large ? gadgets.ink : Qt.alpha(gadgets.ink, 0.7)
                transform: Rotation { origin.x: width / 2; origin.y: 66 + width / 2; angle: index * 30 }
            }
        }
        component Hand: Rectangle {
            property real reach
            property real tail
            property real turn
            x: 77 - width / 2; y: 77 - reach - width / 2
            height: reach + tail + width
            radius: width / 2
            antialiasing: true
            color: gadgets.ink
            transform: Rotation { origin.x: width / 2; origin.y: reach + width / 2; angle: turn }
        }
        Hand { width: 6; reach: 36; tail: 8; turn: (clock.hours % 12) * 30 + clock.minutes / 2 }
        Hand { width: 4; reach: 54; tail: 10; turn: clock.minutes * 6 }
        Hand { width: 1.8; reach: 58; tail: 14; turn: clock.seconds * 6; color: "#ff5a36" }
        Rectangle { x: 72.5; y: 72.5; width: 9; height: 9; radius: 4.5; color: "#ff5a36" }
        Shape {
            anchors.fill: parent
            opacity: 0.2
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeWidth: -1; fillColor: "white"; PathSvg { path: "M15 53A66 66 0 0 1 139 53C107 33 57 73 15 53Z" } }
        }
    }

    // Here the figures themselves are the glass. They bend the wallpaper, which is all that ever lies behind a gadget.
    Gadget {
        id: digital
        name: "digital"
        bare: true
        SystemClock { id: time; enabled: When.ticking; precision: SystemClock.Minutes }
        DigitGlass {
            hours: When.twelve ? time.hours % 12 || 12 : time.hours; minutes: time.minutes
            picture: Settings.all.wallpaper ? Settings.file(Settings.all.wallpaper) : digital.visible ? Qt.resolvedUrl(Look.night ? "night.jpg" : "day.jpg") : ""
            screen: Qt.size(Shelf.wide, Shelf.high)
            zoom: digital.scaled
            at: Qt.point(Shelf.wide - digital.fromRight - (digital.now?.width ?? 0) + digital.box.x, digital.fromTop + digital.box.y)
        }
    }

    Gadget {
        id: weather
        name: "weather"
        buttons: town.visible ? Qt.rect(0, 0, 154, 154) : Qt.rect(0, 0, 0, 0)
        Connections { target: Shelf; function onPressed(kind) { if (kind === "weather") open.used() } }
        WlrLayershell.keyboardFocus: town.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Image {
            visible: !town.visible
            x: 16; y: 16
            width: 60; height: 42
            source: "icons/sky-" + (Weather.picture || "partly") + ".png"
            sourceSize: Qt.size(Math.round(60 * weather.rested * Screen.devicePixelRatio), Math.round(42 * weather.rested * Screen.devicePixelRatio))
            retainWhileLoading: true
        }
        Word { visible: Weather.known && !town.visible; x: 16; y: 78; height: 38; verticalAlignment: Text.AlignVCenter; text: Weather.degrees + "\u00b0"; size: 38; font.weight: Font.Light }
        Word { visible: !town.visible; x: 16; y: Weather.known ? 121 : 78; width: 126; text: Weather.words; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: Weather.known ? 1 : 3 }
        Press {
            id: open
            anchors.fill: parent
            visible: !town.visible
            name: Weather.known ? "Weather in " + Weather.town + ": " + Weather.degrees + " degrees, " + Weather.words : Weather.words
            onUsed: { town.visible = true; typed.text = Settings.all.town ?? ""; typed.forceActiveFocus(); typed.selectAll() }
            Word { visible: weather.over && Weather.known; anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 18 } width: 60; horizontalAlignment: Text.AlignRight; wrapMode: Text.Wrap; size: 11.5; text: Weather.town }
        }
        // While a town is typed the keyboard is here. A click anywhere else ends it.
        HyprlandFocusGrab {
            windows: [weather]
            active: town.visible
            onCleared: town.visible = false
        }
        Item {
            id: town
            visible: false
            anchors.fill: parent
            Word { x: 18; y: 18; size: 13.5; font.weight: Font.DemiBold; text: "Your town" }
            Slab { x: 12; y: 44; width: 130; height: 34; high: Qt.rgba(1, 1, 1, 0.82); dent: Qt.vector3d(1, 3, 0.32) }
            TextInput {
                id: typed
                x: 24; y: 44; width: 106; height: 34
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                color: "#04203a"
                selectionColor: "#2f8fe0"
                font { family: "Inter Variable"; pointSize: 9.75; weight: Font.Medium }
                onAccepted: done.used()
                onActiveFocusChanged: Desk.writing = activeFocus // the keyboard on the screen comes for it too
                Keys.onEscapePressed: town.visible = false
            }
            BlueButton { id: done; x: 12; y: 88; width: 130; height: 32; name: "Show weather"; activeFocusOnTab: false; onUsed: { Settings.set("town", typed.text.trim()); town.visible = false } }
            Word { x: 12; y: 126; width: 130; horizontalAlignment: Text.AlignHCenter; size: 10.5; text: "From open-meteo.com" }
        }
    }

    Gadget {
        id: month
        name: "calendar"
        buttons: Qt.rect(248, 8, 58, 30)
        property int away: 0 // months from this one
        readonly property date first: new Date(today.date.getFullYear(), today.date.getMonth() + away, 1)
        readonly property int lead: (first.getDay() - Qt.locale().firstDayOfWeek + 7) % 7
        // One letter, or the short name's first where a language has no single letters.
        function letter(day) { const n = Qt.locale().dayName(day, Locale.NarrowFormat); return /\d/.test(n) ? Qt.locale().dayName(day, Locale.ShortFormat).charAt(0) : n }
        readonly property int length: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()

        Word { x: 20; y: 14; height: 18; verticalAlignment: Text.AlignVCenter; size: 15; font.weight: Font.DemiBold; text: Qt.formatDate(month.first, "MMMM yyyy") }
        Connections {
            target: Shelf
            // A day opens the calendar there.
            function onPressed(kind, at) {
                const n = Math.floor((at.y - 40) / 26) * 7 + Math.floor((at.x - 20) / (284 / 7)) - 6 - month.lead;
                if (kind === "calendar" && at.y > 40 && n >= 1 && n <= month.length) Quickshell.execDetached(["glos-calendar", Qt.formatDate(new Date(month.first.getFullYear(), month.first.getMonth(), n), "yyyy-MM-dd")]);
            }
            function onRolled(kind, steps) { if (kind === "calendar") month.away -= steps }
        }
        Row {
            // Only under the pointer, so the gadget stays calm.
            visible: month.over || month.away !== 0
            x: 250; y: 10
            spacing: 2
            Press { id: before; width: 26; height: 26; name: "Month before"; onUsed: month.away--; Rectangle { anchors.fill: parent; radius: 13; color: Qt.alpha(gadgets.ink, before.lit ? 0.14 : 0) } Glyph { anchors.centerIn: parent; size: 14; thick: 3; color: gadgets.ink; path: Icons.back } }
            Press { id: after; width: 26; height: 26; name: "Next month"; onUsed: month.away++; Rectangle { anchors.fill: parent; radius: 13; color: Qt.alpha(gadgets.ink, after.lit ? 0.14 : 0) } Glyph { anchors.centerIn: parent; size: 14; thick: 3; color: gadgets.ink; path: Icons.next } }
        }
        Grid {
            x: 20; y: 40
            columns: 7
            Repeater {
                model: 7 + month.lead + month.length
                Item {
                    id: day
                    required property int index
                    readonly property int number: index - 6 - month.lead
                    readonly property bool now: month.away === 0 && number === today.date.getDate()
                    width: 284 / 7; height: 26
                    Rectangle {
                        anchors.fill: parent
                        visible: day.now
                        radius: 13
                        gradient: Gradient { GradientStop { position: 0; color: "#2f8fe0" } GradientStop { position: 1; color: "#0a5fb0" } }
                    }
                    Word {
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        color: day.now ? "white" : gadgets.ink
                        font.weight: day.index < 7 ? Font.DemiBold : Font.Medium
                        text: day.index < 7 ? month.letter((day.index + Qt.locale().firstDayOfWeek) % 7) : day.number > 0 ? day.number : ""
                    }
                }
            }
        }
    }

    // The app folders: the same glass, with the name below it. A click on an app opens it, a click beside it opens the folder.
    Variants {
        model: Shelf.list.map(g => g.kind).filter(k => k.startsWith("folder-"))
        Gadget {
            id: tile
            required property string modelData
            name: modelData
            // Clearer than the other gadgets: there are only pictures on it, no words.
            Binding { target: tile.glass; property: "low"; value: Qt.vector4d(3, 4, 3, Look.dim ? 0.24 : 0.55) }
            Binding { target: tile.glass; property: "high"; value: Look.black ? Qt.rgba(8 / 255, 10 / 255, 14 / 255, Look.cover(0.10, 0.45)) : Look.blue ? Qt.rgba(60 / 255, 160 / 255, 245 / 255, Look.cover(0.10, 0.45)) : Qt.rgba(1, 1, 1, Look.cover(0.02, 0.20)) }
            readonly property var folder: about.folder ?? null
            aside: opened
            readonly property bool opened: Desk.open === "folder" && Desk.folder?.id === folder?.folder && Desk.folder?.y !== undefined // it is what stands there now
            readonly property int spot: over && Shelf.part === "move" ? place(Shelf.pointer) : -1
            function place(at: point): int { // the app there, 9 for the rest of the folder, -1 for none
                const column = Math.floor((at.x - 9) / 68), row = Math.floor((at.y - 9) / 68), n = row * 2 + column;
                if (column < 0 || column > 1 || row < 0 || row > 1) return -1;
                return n < (face.more ? 3 : face.inside.length) ? n : n === 3 && face.more ? 9 : -1;
            }
            Connections {
                target: Shelf
                function onPressed(kind, at) {
                    if (kind !== tile.name) return;
                    const n = tile.place(at), g = tile.now.glass;
                    if (n >= 0 && n < 9) Apps.open(face.inside[n]);
                    else Desk.showFolder(tile.folder.folder, !face.inside.length, g.x + g.width / 2, g.y + g.height / 2);
                }
            }
            Slab {
                visible: tile.spot >= 0
                readonly property int n: Math.min(3, Math.max(0, tile.spot))
                x: 10 + n % 2 * 68; y: 10 + Math.floor(n / 2) * 68; width: 66; height: 66; radius: 20
                high: Qt.rgba(1, 1, 1, Look.dim ? 0.12 : 0.30); lit: Qt.vector3d(1, 0.6, 0.5)
            }
            FolderFace { id: face; x: 16; y: 16; size: 122; gap: 14; sharp: tile.rested; inside: tile.folder?.inside ?? [] }
            Glyph { visible: !face.inside.length; anchors.centerIn: parent; size: 34; thick: 1.8; color: gadgets.ink; opacity: 0.6; path: Icons.plus }
            // At its own size, however large the tile is.
            Words {
                parent: tile.contentItem
                visible: !tile.opened
                x: tile.box.x - 10; y: tile.box.y + tile.box.height + 6; width: tile.box.width + 20; height: 18
                align: Text.AlignHCenter; size: 13; weight: Font.DemiBold; strength: 1; elide: Text.ElideRight
                text: tile.folder?.name ?? ""
            }
        }
    }

    Gadget {
        id: music
        name: "music"
        buttons: player ? Qt.rect(266, 24, 44, 44) : Qt.rect(0, 0, 0, 0)
        readonly property var player: Music.player
        readonly property string cover: player?.trackArtUrl ?? ""

        ClippingRectangle {
            // At its real size, or a large gadget would show a soft picture.
            x: 14; y: 14
            width: 64 * music.scaled; height: width
            scale: 1 / music.scaled; transformOrigin: Item.TopLeft
            radius: 16 * music.scaled
            Rectangle { anchors.fill: parent; color: "#0e6fd0" }
            Item {
                width: 64; height: 64; scale: music.scaled; transformOrigin: Item.TopLeft
                Rectangle { x: 12; y: 18; width: 40; height: 40; radius: 20; color: "#5fe3c0" }
                Shape { anchors.fill: parent; preferredRendererType: Shape.CurveRenderer; ShapePath { strokeWidth: -1; fillColor: Qt.rgba(1, 1, 1, 0.45); PathSvg { path: "M0 30C18 14 40 46 64 22V0H0z" } } }
            }
            Image { anchors.fill: parent; source: music.cover; sourceSize: Qt.size(Math.round(128 * Math.max(1, music.rested)), Math.round(128 * Math.max(1, music.rested))); retainWhileLoading: true; fillMode: Image.PreserveAspectCrop; asynchronous: true }
        }

        Column {
            x: 92; anchors.verticalCenter: parent.verticalCenter
            width: music.player ? 160 : 210
            Word { width: parent.width; elide: Text.ElideRight; size: 14; font.weight: Font.DemiBold; text: music.player ? music.player.trackTitle || music.player.identity : "Nothing is playing" }
            Word { width: parent.width; elide: Text.ElideRight; font.weight: Font.Normal; text: music.player ? music.player.trackArtist || music.player.identity : "Music you start shows up here" }
        }
        Press {
            id: play
            visible: music.player !== null
            x: 266; y: 24
            width: 44; height: 44
            name: music.player?.isPlaying ? "Pause" : "Play"
            onUsed: if (music.player.canTogglePlaying) music.player.togglePlaying()
            Slab {
                anchors.fill: parent
                high: Qt.rgba(1, 1, 1, play.lit ? 0.9 : 0.75); upper: Qt.rgba(1, 1, 1, play.lit ? 0.35 : 0.2); lower: upper; base: Qt.rgba(1, 1, 1, play.lit ? 0.5 : 0.35)
                lit: Qt.vector3d(1, 0, 1)
                drop: Qt.vector3d(2, 6, 0.25)
            }
            Shape {
                anchors.centerIn: parent
                width: 16; height: 18
                preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeWidth: -1; fillColor: "#052440"; PathSvg { path: music.player?.isPlaying ? "M2 1h4v16H2zM10 1h4v16h-4z" : "M3 2.200v13.600a1 1 0 0 0 1.500.9l11-6.800a1 1 0 0 0 0-1.800l-11-6.800A1 1 0 0 0 3 2.200z" } }
            }
        }
    }
}
