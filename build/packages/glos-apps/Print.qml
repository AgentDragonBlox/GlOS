import GlOS
import QtQuick
import QtQuick.Effects

// Print: the sheet as it will come out, and beside it how it should.
AppWindow {
    id: win

    property var given: null // { file, title } of another app that prints
    signal finished(bool sent)
    onClosing: finished(out.done)
    readonly property var files: given ? [given.file] : Qt.application.arguments.slice(1).map(a => a.startsWith("file:") ? decodeURIComponent(a.replace(/^file:\/\//, "")) : a).filter(a => a.startsWith("/"))
    readonly property string about: given ? given.title.replace(/^(Print|Printing)[ :]*/i, "") || "Print" : files.length === 1 ? files[0].split("/").pop() : files.length + " files"
    title: given ? "Print" : "Print " + about
    width: 780; height: 560
    minimumWidth: 620; minimumHeight: 460
    visible: true
    paneLeft: width - 320
    paneBottom: 10

    property string wanted: "" // the printer that was picked; the usual one until then
    readonly property var printer: printers.all.find(p => p.name === wanted) ?? printers.all.find(p => p.usual) ?? printers.all.find(p => p.answers) ?? printers.all[0] ?? null
    property string paperWanted: ""
    readonly property var kinds: papers(printer)
    readonly property string media: {
        const own = printer?.paper ?? "", lies = printer?.loaded ?? []; // what lies in the printer
        return [paperWanted, lies.length && !lies.includes(own) ? "" : own, kinds.find(k => lies.includes(k)), own, kinds[0]].find(k => kinds.includes(k)) ?? "iso_a4_210x297mm";
    }
    property int copies: 1
    property bool grey: false
    property bool both: false
    property string range: "all"
    readonly property string pages: range === "one" ? "" + (sheet.at + 1) : range === "some" ? some.text.replace(/\s/g, "").replace(/[–—]/g, "-") : ""
    readonly property bool pagesFine: range === "all" || /^\d+(-\d+)?(,\d+(-\d+)?)*$/.test(pages) && pages.split(/[,-]/).every(n => n >= 1 && n <= paper.sheets.length)
    readonly property bool can: printer !== null && paper.ready.length > 0 && !paper.busy && pagesFine && sheet.gone === 0
    property bool failed: false

    readonly property var known: ({ iso_a4_210x297mm: "A4", iso_a3_297x420mm: "A3", iso_a5_148x210mm: "A5", iso_a6_105x148mm: "A6", "na_letter_8.5x11in": "Letter", "na_legal_8.5x14in": "Legal", na_ledger_11x17in: "Tabloid", "na_index-4x6_4x6in": "Photo 10 × 15 cm", na_5x7_5x7in: "Photo 13 × 18 cm", "oe_photo-l_3.5x5in": "Photo 9 × 13 cm", "na_govt-letter_8x10in": "Photo 20 × 25 cm", iso_dl_110x220mm: "Envelope DL", iso_c5_162x229mm: "Envelope C5", "na_number-10_4.125x9.5in": "Envelope 10" })
    function papers(p: var): var { return Object.keys(known).filter(k => p?.papers?.includes(k)); }
    function millimetres(media: string): size {
        const m = /_([\d.]+)x([\d.]+)(mm|in)$/.exec(media) ?? ["", "210", "297", "mm"], one = m[3] === "in" ? 25.4 : 1;
        return Qt.size(m[1] * one, m[2] * one);
    }
    function go(): void {
        if (!can) return;
        failed = false;
        const wishes = { copies: copies, media: media, "print-scaling": "auto-fit" };
        if (printer.colour) wishes["print-color-mode"] = grey ? "monochrome" : "color";
        if (printer.sides) wishes.sides = !both ? "one-sided" : paper.sheets[0]?.wide ? "two-sided-short-edge" : "two-sided-long-edge";
        if (pages) wishes["page-ranges"] = pages;
        printers.send(printer.name, paper.ready, wishes, about);
        if (!printers.all.some(p => p.usual)) printers.choose(printer.name); // the first one used is the usual one, until another is picked in Settings
        out.restart();
    }

    Paper { id: paper; files: win.files; size: win.millimetres(win.media) }
    Printers {
        id: printers
        looking: true
        onSent: job => { if (job) out.done = true; else { out.stop(); sheet.gone = 0; win.failed = true; } }
    }
    Timer { running: win.printer !== null; repeat: true; interval: 5000; onTriggered: printers.ask(win.printer.name) }
    Timer { running: out.done && !out.running; interval: 1; onTriggered: win.close() }
    NumberAnimation { id: out; property bool done: false; target: sheet; property: "gone"; from: 0; to: 1; duration: 700; easing.type: Easing.InOutCubic }

    Shortcut { sequences: ["Escape", "Ctrl+W"]; onActivated: win.close() }
    Shortcut { sequences: ["Ctrl+P", "Ctrl+Return"]; onActivated: win.go() }
    Shortcut { sequences: ["Left", "PgUp"]; onActivated: sheet.turn(-1) }
    Shortcut { sequences: ["Right", "PgDown"]; onActivated: sheet.turn(1) }

    frame: [
        GlassText { x: 22; y: 17; width: win.pane.x - 44; size: 14; font.weight: Font.DemiBold; elide: Text.ElideMiddle; text: win.about },
        Item {
            id: sheet
            property int at: 0
            property real gone: 0
            readonly property var now: paper.sheets[Math.min(at, paper.sheets.length - 1)] ?? null
            readonly property size mm: win.millimetres(win.media)
            readonly property real ratio: now?.wide ? mm.height / mm.width : mm.width / mm.height
            function turn(by: int): void { at = Math.max(0, Math.min(paper.sheets.length - 1, at + by)); }
            x: 0; y: 52
            width: win.pane.x; height: win.height - y
            clip: gone > 0
            WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: event => sheet.turn(Roll.pages(event)) }
            RectangularShadow { anchors.fill: page; offset.y: 5; radius: 3; blur: 18; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.34) }
            Rectangle {
                id: page
                readonly property real most: sheet.height - (paper.sheets.length > 1 ? 66 : 32)
                height: Math.min(most, (sheet.width - 52) / sheet.ratio); width: height * sheet.ratio
                x: (sheet.width - width) / 2; y: (most - height) / 2 + 4 + sheet.gone * sheet.height
                radius: 2
                color: "white"
                Image {
                    anchors.fill: parent
                    asynchronous: true; cache: true; retainWhileLoading: true
                    fillMode: Image.PreserveAspectFit
                    source: sheet.now ? "image://sheet/" + sheet.now.page + sheet.now.file.split("/").map(encodeURIComponent).join("/") : ""
                    layer.enabled: win.grey || !(win.printer?.colour ?? true)
                    layer.effect: MultiEffect { saturation: -1 }
                }
            }
            Row {
                visible: paper.sheets.length > 1 && sheet.gone === 0
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
                spacing: 8
                GlassKey { name: "Page before"; path: Icons.back; enabled: sheet.at > 0; onUsed: sheet.turn(-1) }
                GlassText { anchors.verticalCenter: parent.verticalCenter; text: (sheet.at + 1) + " of " + paper.sheets.length }
                GlassKey { name: "Next page"; path: Icons.back; rotation: 180; enabled: sheet.at < paper.sheets.length - 1; onUsed: sheet.turn(1) }
            }
        }
    ]

    Column {
        id: rows
        x: 16; y: 14
        width: parent.width - 32
        spacing: 6
        DeviceCard {
            readonly property var p: win.printer
            width: parent.width
            picture: "set-printer"
            says: p?.says ?? (printers.looked ? "No printer found" : "Looking…")
            how: win.failed ? "It could not be sent" : !p ? (printers.looked ? "Switch it on" : "") : !p.asked ? "" : !p.answers ? "It does not answer" : p.trouble || "Ready"
            bad: win.failed || (p?.asked ?? false) && (!p.answers || p.trouble !== "")
            enabled: printers.all.length > 1
            onUsed: menu.show(printers.all.map(p => ({ name: p.says, tick: p.name === win.printer.name, go: () => win.wanted = p.name })), win.pane.x + 16, win.pane.y + 74)
        }
        Item { width: 1; height: 4 }
        Wish {
            name: "Copies"
            Row {
                spacing: 4
                PageButton { width: 30; name: "−"; Accessible.name: "One less"; enabled: win.copies > 1; onUsed: win.copies-- }
                PageText { width: 34; height: 28; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; strong: true; text: win.copies }
                PageButton { width: 30; name: "+"; Accessible.name: "One more"; enabled: win.copies < 99; onUsed: win.copies++ }
            }
        }
        Wish {
            visible: win.files.length === 1 && paper.sheets.length > 1
            name: "Pages"
            Choice { name: "Pages"; options: [{ value: "all", name: "All" }, { value: "one", name: "This one" }, { value: "some", name: "Some" }]; value: win.range; onPicked: v => { win.range = v; if (v === "some") some.input.forceActiveFocus(); } }
        }
        Field { id: some; visible: win.range === "some"; width: parent.width; height: 32; onPage: true; path: ""; hint: "1-3, 5"; onAccepted: win.go() }
        Wish {
            visible: win.printer?.colour ?? false
            name: "Colour"
            Choice { name: "Colour"; options: [{ value: false, name: "Colour" }, { value: true, name: "Black" }]; value: win.grey; onPicked: v => win.grey = v }
        }
        Wish {
            visible: (win.printer?.sides ?? false) && paper.sheets.length > 1
            name: "Print on"
            Choice { name: "Print on"; options: [{ value: false, name: "One side" }, { value: true, name: "Both sides" }]; value: win.both; onPicked: v => win.both = v }
        }
        Wish {
            visible: win.kinds.length > 0
            name: "Paper"
            PageButton { name: win.known[win.media] ?? ""; onUsed: menu.show(win.kinds.map(k => ({ name: win.known[k], tick: k === win.media, go: () => win.paperWanted = k })), win.width - 230, win.pane.y + rows.y + parent.parent.y + 36) }
        }
    }
    PageText { visible: !paper.busy && paper.sheets.length === 0; x: 16; width: parent.width - 32; anchors { bottom: send.top; bottomMargin: 10 } color: Tone.wrong; text: "This file cannot be opened." }
    PageButton { id: send; x: 16; width: parent.width - 32; height: 36; anchors { bottom: parent.bottom; bottomMargin: 16 } blue: true; name: "Print"; enabled: win.can; onUsed: win.go() }

    Acts { id: menu; parent: win.contentItem }
}
