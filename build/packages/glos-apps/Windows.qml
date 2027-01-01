import GlOS
import QtQuick

// A Windows program that was opened: what it is, one question, and what came of it. The rest happens by itself.
AppWindow {
    id: win

    title: name || "Windows app"
    width: 440; height: 10 + 46 + inside.height + 44
    minimumWidth: 440; maximumWidth: 440
    minimumHeight: 180
    visible: true
    paneLeft: 10; paneTop: 46; paneBottom: 10

    readonly property string file: WinApps.file
    readonly property bool coming: WinApps.opening.length > 0 // started from the start menu: this only says so
    readonly property bool waiting: WinApps.waiting.length > 0 // so was this one, but it needs WebView2 first
    readonly property var it: waiting ? ({ what: "app", name: WinApps.waiting[0], icon: WinApps.waiting[1] }) : coming ? ({ what: "app", name: WinApps.opening[0], icon: WinApps.opening[1] }) : file ? WinApps.look(file) : ({ what: "none" })
    readonly property string name: it.name ?? ""
    readonly property bool setup: it.what === "setup"
    readonly property bool stop: it.what === "none" || it.what === "old" || it.what === "arm"
    // ask, ready (makes its place), busy (it is open), web (may WebView2 be fetched), fetching, going, there, bad
    property string step: waiting ? "web" : coming ? "going" : "ask"
    property int part: 0 // of WebView2, in percent
    property bool later: false // the app is installed, and only this is missing
    property bool plain: false // it is to do without
    property bool anyway: false // the person knows better
    property bool menu: it.menu ?? false
    property bool first: false
    property var got: [] // { entry, name }
    property bool over: false // the installer has ended
    property bool seen: false // and shown its window before
    property int code: 0
    property string wrong
    readonly property bool other: !anyway && !stop && (it.own || it.store || it.never || it.web) ? true : false

    readonly property string line: stop ? (it.what === "arm" ? "It is made for another kind of processor, so it cannot run here." : it.what === "old" ? "It is made for DOS or a very old Windows, which GlOS cannot run." : "This is not a Windows app, or the file is not whole.")
        : step === "bad" ? wrong
        : step === "web" ? "It shows web pages with WebView2, a part made by Microsoft. GlOS can get it from them (about 300 MB). Their terms apply."
        : step === "fetching" ? (part < 100 ? "Getting WebView2 from Microsoft\u2026 " + part + "%" : "Unpacking WebView2\u2026")
        : step === "busy" ? "It is open at the moment. Save your work in it before you go on."
        : step === "ready" ? (first ? "Getting ready for Windows apps. This happens once and takes about a minute." : "Looking for viruses in it, which can take half a minute\u2026")
        : step === "going" ? (setup && over ? "Finishing\u2026" : setup && seen ? "Follow the steps in its own window." : "Opening\u2026")
        : step === "there" ? (got.length > 1 ? got.map(g => g.name).slice(0, 4).join(", ") + (got.length > 4 ? " and more are" : " are") + " in the start menu." : "It is in the start menu.")
        : other && it.own ? "GlOS already has it, made for this computer."
        : other && it.store ? "There is a version made for GlOS in the App store. It works better than this one."
        : other && it.web ? "Its installer only runs on Windows. Word, Excel and the others also work in the browser, with the same account."
        : other ? "This one does not work on GlOS. " + it.never
        : "It gets a place of its own, and can reach your folders such as Documents and Downloads. Only go on if you trust where it came from."

    function begin(close = false): void {
        if (stop || step === "ready" || step === "going" || step === "fetching") return;
        if (waiting) { WinApps.start(WinApps.waiting[2], WinApps.waiting[3], plain); win.close(); return; }
        if (!setup) WinApps.trust(file);
        if (!setup && menu && !it.menu) wantsMenu = true;
        first = !WinApps.prepared();
        got = []; over = false; seen = false; wrong = ""; step = "ready";
        WinApps.go(setup ? "setup" : "once", it.id, file, name, close, plain);
    }
    function fetch(): void { part = 0; step = "fetching"; WinApps.fetch() }
    function without(): void { if (later) { WinApps.leave(it.id); step = "there"; } else { plain = true; begin(); } }
    property bool wantsMenu: false
    Component.onCompleted: if (!stop && !setup && it.trusted) begin()

    Connections {
        target: WinApps
        function onStarted() {
            win.step = "going";
            if (win.wantsMenu) { WinApps.keep(win.it.id, win.file, win.name); win.wantsMenu = false; }
        }
        function onBusy() { win.step = "busy" }
        function onWants(later) { win.later = later; win.step = "web" }
        function onFetched(percent) { win.part = percent }
        function onShown() { if (win.setup) win.seen = true; else win.close(); } // its own window is there
        function onCame(entry, name) { if (!win.got.some(g => g.entry === entry)) win.got = [...win.got, { entry: entry, name: name }]; win.look(); }
        function onEnded(code, seconds) { win.code = code; if (win.setup) { win.over = true; win.look(); } } // it may have started another one, so this is not the end of it
        function onFinished(nothing, wrong) {
            if (win.step === "fetching") { if (wrong) win.fail(wrong); else if (win.later) win.step = "there"; else { win.step = "ask"; win.begin(); } return; }
            if (win.step === "there" || win.step === "bad" || win.step === "busy" || win.step === "web") return;
            win.over = true;
            if (wrong) win.fail(wrong);
            else if (win.setup) { if (!win.look()) win.fail(win.code && !win.seen ? "It stopped right after it started. It may need something that GlOS cannot run." : "Nothing was installed."); }
            else win.fail(win.code ? "It stopped right after it started. It may need something that GlOS cannot run." : "It ran to its end without opening a window.");
        }
    }
    function fail(text: string): void { wrong = text; step = "bad" }
    // The installer is through, and something is in the start menu.
    function look(): bool { if (setup && over && got.length && step === "going") step = "there"; return step === "there" }

    GlassText { parent: win.contentItem; x: 22; y: 10; width: 280; height: 28; text: win.setup ? "Install a Windows app" : "Windows app" }

    Shortcut { sequence: "Escape"; onActivated: if (win.coming || win.step !== "going" && win.step !== "ready" && win.step !== "fetching") win.close() }

    Item {
        id: inside
        x: 22; y: 22
        width: win.pane.width - 44
        readonly property real need: top.height + 18 + (choice.visible ? choice.height + 14 : 0) + buttons.height
        height: need
        onNeedChanged: height = Math.max(height, need) // it never gets smaller, so the buttons stay where they are
        Item {
            id: top
            width: parent.width
            height: Math.max(64, words.height)
            Image {
                id: face
                width: 56; height: 56
                source: win.it.icon || "file:///usr/share/icons/hicolor/256x256/apps/glos-windows-app.png"
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(112, 112)
                smooth: true; mipmap: true
            }
            Column {
                id: words
                x: 74; width: parent.width - 74
                spacing: 3
                PageText { width: parent.width; size: 18; strong: true; text: win.name || win.file.split("/").pop(); maximumLineCount: 2; elide: Text.ElideRight }
                PageText { width: parent.width; visible: text !== "" && win.step === "ask"; faint: true; size: 12; text: win.it.maker ? "It says it is from " + win.it.maker : ""; maximumLineCount: 1; elide: Text.ElideRight }
                Item { width: 1; height: 3 }
                PageText { width: parent.width; text: win.line }
            }
        }
        // For a program that is used as it is: it has no other way into the start menu.
        Press {
            id: choice
            visible: win.step === "ask" && !win.setup && !win.stop && !win.other && !win.it.menu
            anchors { top: top.bottom; topMargin: 14 }
            x: 74; width: parent.width - 74; height: 24
            name: "Add it to the start menu"
            Accessible.role: Accessible.CheckBox
            Accessible.checked: win.menu
            onUsed: win.menu = !win.menu
            Slab {
                y: 2; width: 20; height: 20; radius: 6
                high: win.menu ? "#2f8fe0" : Tone.night ? Qt.rgba(1, 1, 1, 0.14) : "white"
                base: win.menu ? "#1c80d2" : Tone.night ? high : "#e6f3fc"
                lit: Qt.vector3d(1, 0, 0.6)
                Rectangle { visible: !win.menu; anchors.fill: parent; radius: 6; color: "transparent"; border { width: 1; color: Tone.night ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0.1, 0.3, 0.5, 0.45) } }
                Glyph { visible: win.menu; anchors.centerIn: parent; size: 12; thick: 3; color: "white"; path: Icons.tick }
            }
            Rectangle { visible: choice.activeFocus; x: -3; y: -1; width: 26; height: 26; radius: 8; color: "transparent"; border { width: 2; color: "#4aa8ee" } }
            PageText { x: 30; anchors.verticalCenter: parent.verticalCenter; text: choice.name }
        }
        // While something happens
        Item {
            id: bar
            visible: win.step === "ready" || win.step === "going" || win.step === "fetching"
            x: 74; width: parent.width - 74; height: 8
            anchors { bottom: parent.bottom; bottomMargin: 12 }
            clip: true
            Slab { anchors.fill: parent; radius: 4; high: Tone.night ? "#0a1a2f" : "#cfe2ef"; base: Tone.night ? "#1c3350" : "#eef7fc"; dent: Qt.vector3d(1, 2, 0.3) }
            Rectangle {
                visible: win.step === "fetching" && win.part < 100
                width: Math.max(8, bar.width * win.part / 100); height: 8; radius: 4
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#4fb4f6" } GradientStop { position: 1; color: "#1a78d2" } }
                Behavior on width { NumberAnimation { duration: 300 } }
            }
            Rectangle {
                visible: win.step !== "fetching" || win.part >= 100
                width: 90; height: 8; radius: 4
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#4fb4f6" } GradientStop { position: 1; color: "#1a78d2" } }
                SequentialAnimation on x {
                    running: win.visible && bar.visible
                    loops: Animation.Infinite
                    NumberAnimation { from: 0; to: bar.width - 90; duration: 1100; easing.type: Easing.InOutSine }
                    NumberAnimation { from: bar.width - 90; to: 0; duration: 1100; easing.type: Easing.InOutSine }
                }
            }
        }
        Row {
            id: buttons
            anchors { bottom: parent.bottom; right: parent.right }
            spacing: 8
            height: 32
            readonly property var all: win.stop ? [{ name: "Close", blue: true, go: () => win.close() }]
                : win.step === "bad" ? [{ name: "Try again", go: () => win.waiting || win.later ? win.fetch() : win.begin() }, { name: "Close", blue: true, go: () => win.close() }]
                : win.step === "web" ? [{ name: "Without it", go: () => win.without() }, { name: "Get it", blue: true, go: () => win.fetch() }]
                : win.step === "busy" ? [{ name: "Cancel", go: () => win.close() }, { name: "Close it and install", blue: true, go: () => win.begin(true) }]
                : win.step === "there" ? [{ name: "Done", go: () => win.close() }, { name: "Open", blue: true, go: () => { WinApps.launch(win.got[0].entry); win.close(); } }]
                : win.step !== "ask" ? []
                : win.other && win.it.own ? [{ name: "Install this one anyway", go: () => win.anyway = true }, { name: "Open " + win.name, blue: true, go: () => { WinApps.open(win.it.own); win.close(); } }]
                : win.other && win.it.store ? [{ name: "Use this one", go: () => win.anyway = true }, { name: "Show in App store", blue: true, go: () => { WinApps.store(win.it.store); win.close(); } }]
                : win.other && win.it.web ? [{ name: "Close", go: () => win.close() }, { name: "Open " + win.it.web.replace(/^https:\/\/(www\.)?/, ""), blue: true, go: () => { Qt.openUrlExternally(win.it.web); win.close(); } }]
                : win.other ? [{ name: "Try anyway", go: () => win.anyway = true }, { name: "Close", blue: true, go: () => win.close() }]
                : [{ name: "Cancel", go: () => win.close() }, { name: win.setup ? "Install" : "Open", blue: true, go: () => win.begin() }]
            Repeater {
                model: buttons.all
                PageButton { required property var modelData; required property int index; height: 32; name: modelData.name; blue: modelData.blue ?? false; focus: index === buttons.all.length - 1; onUsed: modelData.go() }
            }
        }
    }
}
