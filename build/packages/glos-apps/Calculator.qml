import GlOS
import QtCore as Core
import QtQuick

// Calculator: keys to press, and a line that reads sums the way people write them.
AppWindow {
    id: win

    title: "Calculator"
    width: 336; height: 453
    minimumWidth: 270; minimumHeight: 210
    visible: true
    readonly property bool thin: width < 600
    readonly property bool low: height < 420
    readonly property bool tiny: height < 300 // only the sum itself
    readonly property bool flip: thin && past   // the earlier sums take the place of the keys
    readonly property bool side: !thin && kept.list
    readonly property bool more: !tiny && (!thin || kept.more)
    readonly property bool bar: kept.bar && !tiny
    property bool past: false
    paneLeft: side ? 190 : 10
    paneBottom: bar ? (low ? 46 : 58) : 10

    Core.Settings {
        id: kept
        location: Core.StandardPaths.writableLocation(Core.StandardPaths.GenericDataLocation) + "/glos/calculator.ini"
        property string tape: "[]"
        property bool list: true
        property bool more: false
        property bool bar: false
    }
    property var tape: { try { return JSON.parse(kept.tape) } catch (e) { return [] } }
    function remember(list: var): void { tape = list; kept.tape = JSON.stringify(list) }

    // ---- The sum
    property alias sum: line.text
    property bool done: false
    property bool copied: false
    readonly property var got: Sums.ask(sum)
    readonly property string answer: got.ok ? got.value + (got.unit ? " " + got.unit : "") : ""
    readonly property string bare: got.ok ? got.value.replace(/,/g, "") : ""
    function set(text: string, end: bool): void { line.text = text; line.cursorPosition = text.length; done = end; copied = false; line.forceActiveFocus() }
    function equals(): void {
        if (!sum.trim() || !got.ok) return;
        if (!done) Sums.keep(sum);
        if (tape[0]?.[0] !== sum) remember([[sum, answer], ...tape.filter(t => t[0] !== sum)].slice(0, 30));
        done = true;
        line.cursorPosition = sum.length;
    }
    function copy(): void { Sums.copy(answer); copied = true }
    function press(k: string): void {
        const sign = /^[+−×÷^]$/.test(k), x = done ? "" : sum;
        if (k === "=") return equals();
        if (k === "C") return set("", false);
        if (k === "del") return set(sum.replace(/(\s*[+−×÷^]\s*|(sin|cos|tan|ln|log)\(|√\(|[^]\s*)$/, ""), false);
        if (sign) {
            if (k === "−" && !done && (/[(×÷^]\s*$/.test(sum) || !sum.trim())) return set(sum + "−", false);
            const before = (done ? bare : sum).replace(/\s*[+−×÷^]\s*$/, "").replace(/\s+$/, "");
            return set((before || "0") + (k === "^" ? "^" : " " + k + " "), false);
        }
        if (k === "%" || k === "x²") return set((done ? bare : sum.replace(/\s+$/, "") || "0") + (k === "%" ? "%" : "²"), false);
        if (k === "( )") {
            const open = (x.match(/\(/g) || []).length, shut = (x.match(/\)/g) || []).length;
            return set(x + (open > shut && /[\d)%π²e]\s*$/.test(x) ? ")" : "("), false);
        }
        if (k === ".") {
            const last = /[\d.]*$/.exec(x)[0];
            if (!last.includes(".")) set(x + (last ? "." : "0."), false);
            return;
        }
        set(x + (/^(sin|cos|tan|ln|log|√)$/.test(k) ? k + "(" : k), false);
    }
    function typed(): void { // after a finished sum, a sign goes on with the answer and a number starts a new one
        const at = line.cursorPosition, now = Sums.tidy(line.text), k = now.slice(-1);
        copied = past = false;
        if (done && now.length === was.length + 1 && now.startsWith(was)) return set(/[+−×÷^]/.test(k) ? bare + " " + k + " " : k === "%" || k === " " ? bare + k : k, false);
        done = false;
        if (now !== line.text) { line.text = now; line.cursorPosition = at; }
    }
    property string was: ""
    onDoneChanged: was = sum

    readonly property var ideas: [["Part of a number", "20% of 85"], ["Money off", "15% off 60"], ["Add a tip", "48 + 15%"], ["Split a bill", "split 96 by 4"], ["Distance", "12 km in miles"], ["Weight", "5 kg in pounds"], ["Temperature", "100 °F in °C"], ["Time", "3 hours in minutes"]]
    function tips(): void {
        menu.show(ideas.map(([name, sum]) => ({ name: name, key: sum, go: () => { win.set(sum, false); const n = /[\d.]+/.exec(sum); line.select(n.index, n.index + n[0].length); } })), side ? 188 : 8, height);
        menu.least = thin ? width - 16 : 316;
    }
    Shortcut { sequences: [StandardKey.Copy]; enabled: line.selectedText === ""; onActivated: if (win.got.ok && !win.got.empty) win.copy() }

    frame: [
        BackButton { x: 12; y: 9; size: 17; thick: 2.7; name: "Earlier sums"; path: win.flip ? Icons.keys : Icons.past; onUsed: { if (win.thin) win.past = !win.past; else kept.list = !kept.list; line.forceActiveFocus() } },
        GlassText { x: 57; y: 9; width: win.width - 57 - 156; height: 34; size: 14; weight: Font.DemiBold; text: "Calculator" },
        GlassKey {
            x: win.width - 150; y: 11; name: "More"; size: 18; thick: 3.4; path: Icons.more
            onUsed: menu.show([{ name: "Earlier sums", tick: win.side || win.flip, go: () => { if (win.thin) win.past = !win.past; else kept.list = !kept.list } }, { name: "More keys", off: !win.thin || win.tiny, tick: kept.more, go: () => { kept.more = !kept.more; win.past = false } }, { name: "Copy answer", key: "Ctrl+C", off: win.flip || !win.got.ok || win.got.empty, go: () => win.copy() }, { name: "Clear earlier sums", off: !win.tape.length || !(win.flip || win.side), go: () => win.remember([]) }, { name: "Things you can type", off: win.flip || win.tiny, go: () => win.tips() }, { name: "Details bar", off: win.tiny, tick: kept.bar, go: () => kept.bar = !kept.bar }], win.width - 266, 47)
        },
        Item {
            visible: win.side
            x: 10; y: 52; width: 170; height: win.height - 62
            GlassText { x: 9; height: 30; width: 100; weight: Font.DemiBold; text: "Earlier sums" }
            Press {
                visible: win.tape.length > 0
                anchors.right: parent.right
                y: 2; width: clear.implicitWidth + 18; height: 26
                name: "Clear"
                onUsed: win.remember([])
                Rectangle { anchors.fill: parent; radius: 13; visible: parent.lit; color: Qt.rgba(1, 1, 1, Look.dim ? 0.18 : 0.38) }
                GlassText { id: clear; anchors.centerIn: parent; size: 12; text: "Clear" }
            }
            Tape { y: 30; width: parent.width; height: parent.height - 30 }
        },
        Item {
            visible: win.bar
            x: win.side ? 194 : 14; y: win.height - win.paneBottom
            width: win.width - x - 10; height: win.paneBottom
            Press {
                id: tip
                enabled: !win.flip
                x: -4; anchors.verticalCenter: parent.verticalCenter
                width: Math.min(words.x + Math.max(head.implicitWidth, sub.implicitWidth) + 34, (copyKey.visible ? copyKey.x - 6 : parent.width) + 4); height: win.low ? 38 : 46
                name: "Things you can type"
                onUsed: win.tips()
                Rectangle { anchors.fill: parent; radius: 14; visible: tip.enabled && tip.lit; color: Qt.rgba(1, 1, 1, Look.dim ? 0.18 : 0.38) }
                Image { id: art; x: 4; anchors.verticalCenter: parent.verticalCenter; width: win.low ? 32 : 40; height: width; sourceSize: Qt.size(128, 128); mipmap: true; source: "file:///usr/share/glos/shell/icons/icon-calculator.png" }
                Column {
                    id: words
                    x: art.x + art.width + 10; width: parent.width - x - 30
                    anchors.verticalCenter: parent.verticalCenter
                    GlassText { id: head; width: parent.width; height: 17; size: 14; weight: Font.DemiBold; text: win.flip ? (win.tape.length === 1 ? "1 earlier sum" : win.tape.length ? win.tape.length + " earlier sums" : "Nothing here yet") : !win.got.ok ? win.got.why : win.copied ? "Copied" : win.got.head ?? "Words work too" }
                    GlassText { id: sub; width: parent.width; height: 17; text: win.flip ? (win.tape.length ? "Click one to use it again" : "Sums you finish show up here") : !win.got.ok ? win.got.hint : win.copied ? win.answer : win.got.sub ?? "Try \u201c20% of 85\u201d" }
                }
                Glyph { visible: tip.enabled; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } size: 14; thick: 2.4; color: Tone.glassInk; path: "M6 9l6 6 6-6" }
            }
            GlassButton { id: copyKey; visible: win.flip ? win.tape.length > 0 : win.got.ok && !win.got.empty; anchors { right: parent.right; verticalCenter: parent.verticalCenter } name: win.flip ? "Clear list" : "Copy"; onUsed: win.flip ? win.remember([]) : win.copy() }
        }
    ]

    component Tape: ListView {
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        model: win.tape
        delegate: Press {
            id: one
            required property var modelData
            width: ListView.view.width; height: 51
            name: modelData[0] + " is " + modelData[1]
            onUsed: { win.past = false; win.set(modelData[0], true) }
            Rectangle { anchors.fill: parent; radius: 11; visible: one.lit; color: Qt.rgba(1, 1, 1, Look.dim ? 0.14 : 0.36) }
            GlassText { x: 10; y: 6; width: parent.width - 20; height: 16; size: 12; align: Text.AlignRight; text: one.modelData[0] }
            GlassText { x: 10; y: 22; width: parent.width - 20; height: 22; size: 17; weight: Font.DemiBold; align: Text.AlignRight; text: one.modelData[1] }
        }
        GlassText { visible: parent.count === 0; x: 9; y: 6; width: parent.width - 18; size: 12; font.pointSize: 9; text: "Sums you finish show up here." }
    }
    component Key: Press {
        id: key
        property string kind: "num"
        property string sign
        readonly property bool dk: win.dim
        readonly property color body: kind === "num" ? Qt.rgba(1, 1, 1, dk ? 0.10 : 0.50) : kind === "op" ? (!dk ? Qt.rgba(92 / 255, 176 / 255, 236 / 255, 0.42) : Look.blue ? Qt.rgba(90 / 255, 170 / 255, 240 / 255, 0.26) : Qt.rgba(1, 1, 1, 0.16)) : dk ? Qt.rgba(0, 0, 0, 0.18) : Qt.rgba(0, 70 / 255, 130 / 255, 0.09)
        function over(a: real): color { // a white shine of strength 'a' on the key
            if (kind === "more") a = 0;
            a = pressed ? a * 0.3 : lit ? Math.min(1, a + (dk ? 0.08 : 0.16)) : a;
            const all = a + (1 - a) * body.a, on = c => (a + (1 - a) * body.a * c) / Math.max(all, 0.001);
            return Qt.rgba(on(body.r), on(body.g), on(body.b), all);
        }
        activeFocusOnTab: true
        name: ({ "( )": "Bracket", "÷": "Divide", "×": "Times", "−": "Minus", "+": "Plus", "=": "Equals", del: "Delete", C: "Clear", "%": "Percent", ".": "Point", "^": "To the power of", "√": "Square root", "x²": "Squared" })[sign] ?? sign
        onUsed: win.press(sign)
        Slab {
            anchors.fill: parent
            radius: win.low || (win.thin && win.more) ? 10 : 13
            glossy: key.kind !== "more"
            high: key.kind === "eq" ? (key.lit ? "#46a1ec" : "#2f8fe0") : key.over(key.dk ? 0.13 : 0.62)
            upper: key.kind === "eq" ? (key.lit ? "#1d80d6" : "#1470c4") : key.over(key.dk ? 0.05 : 0.20)
            lower: key.kind === "eq" ? "#0a5fb0" : key.over(0); base: key.kind === "eq" ? "#1c80d2" : key.over(0)
            lit: key.kind === "more" ? Qt.vector3d(0, 0, 0) : Qt.vector3d(1, 0, key.kind === "eq" ? 0.7 : key.dk ? 0.24 : 0.95)
            ring: Qt.vector2d(1, key.kind === "eq" ? 0 : key.kind === "more" ? (key.dk ? 0.08 : 0.4) : key.dk ? 0.07 : 0.35)
            drop: key.kind === "more" ? Qt.vector3d(0, 0, 0) : key.kind === "eq" ? Qt.vector3d(2, 6, 0.35) : Qt.vector3d(1, 3, key.dk ? 0.3 : 0.2)
        }
        Rectangle { anchors { fill: parent; margins: -2 } visible: key.activeFocus; radius: 14; color: "transparent"; border { width: 2; color: "#2f97e4" } }
        Glyph { visible: key.sign === "del"; anchors.centerIn: parent; size: 20 * sheet.grow; thick: 1.8; color: win.ink; path: Icons.wipe }
        Text { visible: key.sign !== "del"; anchors.centerIn: parent; text: key.sign === "^" ? "xʸ" : key.sign; color: key.kind === "eq" ? "white" : win.ink; font { family: "Inter Variable"; pixelSize: key.kind === "more" ? 15 * sheet.grow : win.low ? 16 : 19 * sheet.grow; weight: Font.Medium } }
    }
    component Board: Grid {
        id: keys
        property var signs
        property string kind
        property real cellW: (width - (columns - 1) * spacing) / columns
        property real cellH: (height - (rows - 1) * spacing) / rows
        spacing: win.low || (win.thin && win.more) ? 5 : 7
        Repeater {
            model: keys.signs
            Key { required property string modelData; required property int index; width: keys.cellW; height: keys.cellH; sign: modelData; kind: keys.kind || (modelData === "=" ? "eq" : index < 3 || index % 4 === 3 ? "op" : "num") }
        }
    }

    MouseArea { visible: win.flip; z: 1; anchors.fill: parent }
    Tape { visible: win.flip; z: 2; anchors { fill: parent; margins: 10 } }
    Item {
        id: sheet
        opacity: win.flip ? 0 : 1 // still there, so that typing goes on
        readonly property real edge: win.low ? 10 : 12
        // In a large window the keys and their signs grow together.
        readonly property real grow: Math.max(1, Math.min(1.5, parent.width / 900, parent.height / 600))
        width: Math.min(780 * grow, parent.width - 2 * edge); height: Math.min(560 * grow, parent.height - edge - (win.low ? 6 : 10))
        anchors.horizontalCenter: parent.horizontalCenter
        y: (win.low ? 6 : 10) + (parent.height - edge - (win.low ? 6 : 10) - height) / 2

        Slab {
            id: well
            width: parent.width; height: win.tiny ? parent.height : win.low ? 64 : 96 * sheet.grow
            radius: 11
            high: win.dim ? Qt.rgba(0, 0, 0, 0.2) : Qt.rgba(1, 1, 1, 0.36)
            dent: Qt.vector3d(1, 4, win.dim ? 0.45 : 0.2)
            ring: Qt.vector2d(1, win.dim ? 0.09 : 0.5)
            MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onPressed: line.forceActiveFocus() }
            TextInput {
                id: line
                x: 14; y: win.low && !win.tiny ? 5 : 8; width: parent.width - 28; height: 22 * sheet.grow
                clip: true
                focus: true
                horizontalAlignment: TextInput.AlignRight
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: true
                maximumLength: 1000
                color: win.ink
                selectionColor: "#2f97e4"; selectedTextColor: "white"
                font { family: "Inter Variable"; pixelSize: win.low ? 15 : 17 * sheet.grow; weight: Font.Medium }
                Accessible.name: "Your sum"
                onTextEdited: win.typed()
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.text === "=") win.equals();
                    else if (event.key === Qt.Key_Escape && text) win.set("", false);
                    else return;
                    event.accepted = true;
                }
                Text { visible: !line.text; anchors.fill: parent; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter; rightPadding: 3; elide: Text.ElideRight; text: "Type a sum, or 20% of 85"; color: win.ink; opacity: 0.72; font: line.font }
            }
            Text { visible: win.copied && !win.bar; x: 14; anchors { bottom: parent.bottom; bottomMargin: 10 } text: "Copied"; color: win.ink; font { family: "Inter Variable"; pixelSize: 13; weight: Font.DemiBold } }
            Row {
                anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: win.low && !win.tiny ? 0 : 6 }
                spacing: 7
                opacity: win.done || !win.sum ? 1 : 0.74
                Accessible.role: Accessible.StaticText
                Accessible.name: win.answer
                Text {
                    id: big
                    readonly property int long: text.length + (win.got.unit ? Math.ceil(win.got.unit.length * 0.55) + 1 : 0)
                    visible: win.got.ok
                    text: win.got.ok ? win.got.value : ""
                    color: win.ink
                    lineHeight: 1.1
                    font { family: "Inter Variable"; weight: Font.DemiBold; features: ({ tnum: 1 }); letterSpacing: -0.02 * big.high; pixelSize: big.high }
                    readonly property real high: (long <= 9 ? 44 : long <= 13 ? 35 : long <= 17 ? 27 : 21) * (win.low && !win.tiny ? 0.66 : 1) * Math.min(1, well.width / 290) * sheet.grow
                }
                Text { visible: !!win.got.unit; anchors { baseline: big.baseline } text: win.got.unit ?? ""; color: win.ink; font { family: "Inter Variable"; pixelSize: 18 * sheet.grow; weight: Font.DemiBold } }
                Text { visible: !win.got.ok; bottomPadding: 5; text: win.got.why ?? ""; color: win.ink; font { family: "Inter Variable"; pixelSize: 15; weight: Font.DemiBold } }
            }
        }
        Item {
            id: board
            visible: !win.tiny && !win.flip
            y: well.height + (win.low ? 6 : 10)
            width: parent.width; height: parent.height - y
            readonly property real gap: main.spacing
            Board { id: extra; visible: win.more; kind: "more"; signs: ["√", "x²", "^", "π", "e", "sin", "cos", "tan", "ln", "log"]; columns: win.thin ? 5 : 2; rows: win.thin ? 2 : 5; width: win.thin ? parent.width : (parent.width - board.gap) / 3.1; height: win.thin ? (parent.height - board.gap) * 2 / 7 : parent.height }
            Board { id: main; signs: ["C", "( )", "%", "÷", "7", "8", "9", "×", "4", "5", "6", "−", "1", "2", "3", "+", "0", ".", "del", "="]; columns: 4; rows: 5; x: win.more && !win.thin ? extra.width + board.gap : 0; y: win.more && win.thin ? extra.height + board.gap : 0; width: parent.width - x; height: parent.height - y }
        }
    }
    Acts { id: menu; parent: win.contentItem }
}
