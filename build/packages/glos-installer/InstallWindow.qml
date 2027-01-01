import GlOS
import QtQuick
import QtQuick.Shapes

// The steps, one after another, in one window that is glass all through.
AppWindow {
    id: win

    title: "Install GlOS"
    width: 860; height: 530
    minimumWidth: 760; minimumHeight: 500
    visible: Plan.at === "steps" || Plan.at === "run"
    paper: true; frosted: true
    noButtons: true
    paneTop: 8; paneBottom: 58; paneRadius: 16
    readonly property bool running: Plan.at === "run"
    onClosing: close => { if (running) close.accepted = false; else Qt.quit() }

    function next(): void {
        if (!Plan.ready || !frameReady) return;
        if (Plan.step < 5) { Plan.go(Plan.step + 1); return; }
        if (Plan.way === "free") {
            sure.show(Plan.windows ? "Install GlOS next to Windows?" : "Install GlOS in the free space?", "GlOS gets the " + Plan.gb(Plan.disk.free) + " that nothing uses. " + Plan.loss,
                [{ name: "Cancel" }, { name: "Install", blue: true, go: () => Plan.install() }]);
            return;
        }
        if (Plan.way === "hand") {
            sure.show(Plan.hand.erased ? "Erase what you chose and install GlOS?" : "Install GlOS in the free space?", "GlOS gets " + Plan.gb(Plan.hand.bytes) + ". " + Plan.loss + (Plan.hand.erased ? " This cannot be undone." : ""),
                [{ name: "Cancel" }, { name: Plan.hand.erased ? "Erase and install" : "Install", blue: true, go: () => Plan.install() }]);
            return;
        }
        if (Plan.way === "again") {
            sure.show("Erase the old GlOS and install the new one?", Plan.loss, [{ name: "Cancel" }, { name: "Erase and install", blue: true, go: () => Plan.install() }]);
            return;
        }
        sure.show("Erase this disk and install GlOS?", (Plan.disk.name || "The disk") + ", " + Plan.gb(Plan.disk.size) + ". " + Plan.loss + " This cannot be undone.",
            [{ name: "Cancel" }, { name: "Erase and install", blue: true, go: () => Plan.install() }]);
    }
    function back(): void { if (running) return; if (Plan.step === 2 && Plan.way === "hand") { Plan.way = ""; return; } if (Plan.step > 0) Plan.step -= 1; else Plan.at = "hello" }
    readonly property bool frameReady: !sure.open
    function settle(): void { if (running) return; if (page.item?.start) page.item.start.forceActiveFocus(); else { onward.focus = false; onward.forceActiveFocus(); } } // so Enter alone goes on. A button that was off keeps a dead focus, so it lets go first
    onVisibleChanged: if (visible) Qt.callLater(settle)
    Shortcut { sequences: [StandardKey.Back]; onActivated: win.back() }

    frame: [ // in the order of the Tab key: what leads on comes right after the page
        GlassButton {
            id: onward
            visible: !win.running
            x: win.width - 12 - width; y: win.height - 48
            width: Math.max(96, implicitWidth); height: 38
            blue: true
            enabled: Plan.ready
            onEnabledChanged: if (enabled && Plan.step === 5) Qt.callLater(win.settle) // the stick has just been checked
            name: Plan.step === 5 ? "Install" : Plan.step === 0 && !Machine.online ? "Skip" : "Next"
            onUsed: win.next()
        },
        BackButton { x: 12; y: 10; enabled: !win.running; opacity: enabled ? 1 : 0.45; onUsed: win.back() },
        GlassText { x: 57; y: 10; height: 34; size: 16; weight: Font.DemiBold; text: "Install GlOS" },
        Column {
            x: 9; y: 62
            width: 172
            spacing: 2
            Repeater {
                model: Plan.names
                Press {
                    id: row
                    required property string modelData
                    required property int index
                    readonly property bool now: Plan.step === index && !win.running
                    readonly property bool done: win.running || index < Plan.step
                    name: modelData
                    width: 172; height: 38
                    enabled: !win.running && index <= Plan.far && !now
                    onUsed: Plan.step = index
                    Slab { anchors.fill: parent; radius: 12; visible: row.now; high: Tone.plate; lit: Qt.vector3d(1, 0, Look.dim ? 0.3 : 0.8) }
                    Rectangle { anchors.fill: parent; radius: 12; visible: row.lit && !row.now && row.enabled; color: Qt.rgba(1, 1, 1, Look.dim ? 0.12 : 0.32) }
                    InstallDot { x: 11; anchors.verticalCenter: parent.verticalCenter; done: row.done; now: row.now; ink: Tone.glassInk }
                    GlassText { x: 38; width: parent.width - 48; height: parent.height; size: 15; weight: row.now ? Font.DemiBold : Font.Medium; text: row.name }
                }
            }
        },
        GlassText {
            x: win.paneLeft + 16; y: win.height - 48; width: win.width - x - 170; height: 38
            size: 14
            text: win.running ? (Plan.wrong !== "" ? "" : "Keep the charger plugged in and leave the USB stick where it is.")
                : Plan.step === 5 && Plan.stick === "" ? "Checking the USB stick, " + Plan.read + "% done"
                : Plan.step === 5 && Machine.hasBattery && !Machine.charging ? "Plug in the charger first. Nothing has changed yet."
                : "Nothing changes on your computer yet."
        }
    ]

    Loader {
        id: page
        anchors.fill: parent
        // The question on top is glass, so what lies under it steps aside.
        layer.enabled: sure.open
        layer.effect: ShaderEffect {
            property vector2d full: Qt.vector2d(page.width, page.height)
            property vector4d box: Qt.vector4d(sure.card.x - win.pane.x, sure.card.y - win.pane.y, sure.card.width, sure.card.height)
            property real radius: sure.card.radius
            fragmentShader: "qrc:/glos/cut.frag.qsb"
        }
        onLoaded: Qt.callLater(win.settle)
        source: "Install" + (win.running ? "Run" : Plan.step === 2 && Plan.way === "hand" && Plan.disk ? "Hand" : Plan.steps[Plan.step]) + ".qml"
    }
    Ask { id: sure; parent: win.contentItem; careful: true; clear: true }
}
