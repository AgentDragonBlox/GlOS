import GlOS
import QtQuick
import QtQuick.Effects

// A PDF document to read: its sheets lie on the glass one below the other, and small ones stand at the left to jump to.
AppWindow {
    id: win

    readonly property string file: { const a = Qt.application.arguments[1] ?? ""; return a.startsWith("file:") ? decodeURIComponent(a.replace(/^file:\/\//, "")) : a; }
    readonly property string about: file.split("/").pop()
    title: about || "PDF viewer"
    width: 900; height: 640
    minimumWidth: 480; minimumHeight: 320
    visible: true
    readonly property bool slim: width < 700
    readonly property bool rail: (Settings.all.pdfRail ?? true) && pdf.pages.length > 1 && !slim
    paneLeft: rail ? 138 : 10
    paneBottom: 10

    PdfFile { id: pdf; onChanged: if (how === "locked" || how === "wrong") { word.text = ""; word.input.forceActiveFocus(); } else if (how === "ready") { view.fit(); desk.forceActiveFocus(); } onHitsChanged: if (find.fresh && hits.length) { find.fresh = false; find.go(find.nearest()); } }
    Component.onCompleted: { if (file) pdf.open(file); else pdf.how = "bad"; desk.forceActiveFocus(); }

    // ---- What can be done
    function copy(): void { if (view.picked) pdf.copy(pdf.text(view.from.page, view.from.word, view.to.page, view.to.word)); }
    function pickAll(): void { const last = pdf.pages.length - 1; view.a = { page: 0, word: 0 }; view.b = { page: last, word: Math.max(0, pdf.count(last) - 1) }; }
    function onPaper(): void { Computer.start(["glos-print", file]); }
    readonly property bool ready: pdf.how === "ready"
    function acts(): var {
        const others = Computer.appsFor(file).filter(a => !/^glos-(pdf|print)/.test(a.id)).slice(0, 4);
        return [{ name: "Copy", key: "Ctrl+C", off: !view.picked, go: () => copy() }, { name: "Select all", key: "Ctrl+A", off: !ready || !pdf.told, go: () => pickAll() }, { name: "Print", key: "Ctrl+P", off: !ready || word.text !== "", go: () => onPaper() },
            { name: "As wide as the window", line: true, off: !ready, tick: view.how === "wide", go: () => view.size("wide") }, { name: "Whole page", key: "Ctrl+0", off: !ready, tick: view.how === "page", go: () => view.size("page") }, { name: "Real size", key: "Ctrl+1", off: !ready, go: () => view.zoomTo(96 / 72) },
            { name: "Turn", key: "Ctrl+R", off: !ready, go: () => view.turnBy(1) }, { name: "Small pages at the side", off: !ready || slim || pdf.pages.length < 2, tick: Settings.all.pdfRail ?? true, go: () => Settings.set("pdfRail", !(Settings.all.pdfRail ?? true)) },
            ...others.map((a, n) => ({ name: "Open with " + a.name, line: n === 0, go: () => Computer.openWith(file, a.id, false) })), { name: "Show in its folder", line: !others.length, go: () => Computer.start(["glos-files", "--show", file]) }];
    }
    Shortcut { sequences: ["Ctrl+W", "Ctrl+Q"]; onActivated: win.close() }
    Shortcut { sequences: ["Ctrl+P"]; enabled: win.ready && word.text === ""; onActivated: win.onPaper() }
    Shortcut { sequences: ["Ctrl+F", "F3"]; enabled: win.ready; onActivated: { find.input.forceActiveFocus(); find.input.selectAll(); } }
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; enabled: win.ready; onActivated: view.zoomBy(1.2) }
    Shortcut { sequences: ["Ctrl+-"]; enabled: win.ready; onActivated: view.zoomBy(1 / 1.2) }
    Shortcut { sequences: ["Ctrl+0"]; enabled: win.ready; onActivated: view.size("page") }
    Shortcut { sequences: ["Ctrl+1"]; enabled: win.ready; onActivated: view.zoomTo(96 / 72) }
    Shortcut { sequences: ["Ctrl+R"]; enabled: win.ready; onActivated: view.turnBy(1) }
    Shortcut { sequences: ["Ctrl+G"]; enabled: win.ready; onActivated: pill.ask() }

    frame: [
        GlassText { x: 20; y: 16; width: bar.x - 34; size: 14; weight: Font.DemiBold; elide: Text.ElideMiddle; text: win.about },
        Row {
            id: bar
            visible: win.ready
            x: win.width - 122 - width; y: 11
            spacing: 2
            Field {
                id: find
                property int at: -1
                property bool fresh: false
                readonly property var hit: pdf.hits[at] ?? null
                readonly property var onPages: { const all = {}; pdf.hits.forEach((h, n) => (all[h.page] = all[h.page] ?? []).push({ n: n, boxes: h.boxes })); return all; }
                width: win.slim ? 150 : 210
                hint: "Search"
                function nearest(): int { const n = pdf.hits.findIndex(h => h.page >= view.page); return n < 0 ? 0 : n; }
                function go(n: int): void { if (!pdf.hits.length) return; at = (n + pdf.hits.length) % pdf.hits.length; view.showBox(hit.page, hit.boxes[0]); }
                function look(): void { at = -1; fresh = text.trim() !== ""; pdf.find(text); }
                onTyped: wait.restart()
                onAccepted: if (wait.running) { wait.stop(); look(); } else go(at + (shift.on ? -1 : 1))
                onEscaped: { text = ""; look(); desk.forceActiveFocus(); }
                Timer { id: wait; interval: 220; onTriggered: find.look() }
                QtObject { id: shift; property bool on: false }
                Keys.onPressed: event => { shift.on = !!(event.modifiers & Qt.ShiftModifier); event.accepted = false; }
                input.rightPadding: count.visible ? count.implicitWidth + 8 : 0
                GlassText { id: count; visible: find.text.trim() !== "" && !wait.running; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } opacity: 0.8; text: pdf.hits.length ? (find.at + 1) + " of " + pdf.hits.length : pdf.told < pdf.pages.length ? "\u2026" : "None" }
            }
            GlassKey { visible: pdf.hits.length > 1; name: "The one before"; path: Icons.down; rotation: 180; thick: 3; size: 12; onUsed: find.go(find.at - 1) }
            GlassKey { visible: pdf.hits.length > 1; name: "The next one"; path: Icons.down; thick: 3; size: 12; onUsed: find.go(find.at + 1) }
            Item { width: 6; height: 1 }
            GlassKey { name: "Smaller"; path: "M6 12h12"; thick: 2.6; onUsed: view.zoomBy(1 / 1.2) }
            GlassText { visible: !win.slim; width: 42; height: 30; align: Text.AlignHCenter; text: Math.round(view.zoom * 75) + "%" }
            GlassKey { name: "Larger"; path: "M6 12h12M12 6v12"; thick: 2.6; onUsed: view.zoomBy(1.2) }
            GlassKey { id: more; name: "More"; size: 18; thick: 3.4; path: Icons.more; onUsed: menu.show(win.acts(), win.width - 330, 46) }
        },
        // ---- The small pages
        ListView {
            id: small
            visible: win.rail
            x: 10; y: 52
            width: 118; height: win.height - y - (win.filled ? 0 : 10)
            clip: true
            topMargin: 6; bottomMargin: 10
            spacing: 4
            acceptedButtons: Qt.NoButton
            boundsBehavior: Flickable.StopAtBounds
            model: win.rail ? pdf.pages.length : 0
            currentIndex: view.page
            highlightMoveDuration: 180
            highlightFollowsCurrentItem: false
            onCurrentIndexChanged: if (!small.moving) positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: Press {
                id: leaf
                required property int index
                readonly property var p: view.sizes[index] ?? ({ w: 1, h: 1 })
                readonly property bool now: index === view.page
                name: "Page " + (index + 1)
                width: small.width; height: sheet.height + 28
                onUsed: { view.showPage(index); desk.forceActiveFocus(); }
                Slab { anchors { fill: parent; margins: 1 } radius: 14; visible: leaf.now || leaf.lit; opacity: leaf.now ? 1 : 0.5; high: Tone.plate; lit: Qt.vector3d(1, 0, 0.6) }
                RectangularShadow { anchors.fill: sheet; offset.y: 2; blur: 7; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.3) }
                Rectangle {
                    id: sheet
                    readonly property real share: Math.min(76 / leaf.p.w, 104 / leaf.p.h)
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 7; width: Math.round(leaf.p.w * share); height: Math.round(leaf.p.h * share)
                    radius: 2
                    color: "white"
                    Image { readonly property bool lies: view.turn % 2; anchors.centerIn: parent; width: lies ? sheet.height : sheet.width; height: lies ? sheet.width : sheet.height; rotation: view.turn * 90; asynchronous: true; source: view.picture(leaf.index); sourceSize.width: Math.ceil(76 * win.dots) }
                }
                GlassText { anchors { bottom: parent.bottom; bottomMargin: 4 } width: parent.width; align: Text.AlignHCenter; size: 11.5; weight: leaf.now ? Font.DemiBold : Font.Medium; text: leaf.index + 1 }
            }
            Rectangle { parent: small; visible: small.contentHeight > small.height; anchors.right: parent.right; width: 3; radius: 1.5; color: Tone.glassInk; opacity: small.moving ? 0.5 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } height: Math.max(24, small.height * small.visibleArea.heightRatio); y: small.height * small.visibleArea.yPosition }
        }
    ]
    readonly property real dots: Screen.devicePixelRatio

    Item {
        id: desk
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            const ctrl = event.modifiers & Qt.ControlModifier, far = view.height * 0.9;
            event.accepted = true;
            switch (event.key) {
            case Qt.Key_Down: view.by(60); break;
            case Qt.Key_Up: view.by(-60); break;
            case Qt.Key_Space: view.by(event.modifiers & Qt.ShiftModifier ? -far : far); break;
            case Qt.Key_PageDown: case Qt.Key_Right: view.showPage(view.page + 1); break;
            case Qt.Key_PageUp: case Qt.Key_Left: view.showPage(view.page - 1); break;
            case Qt.Key_Home: view.showPage(0); break;
            case Qt.Key_End: view.showPage(pdf.pages.length - 1); break;
            case Qt.Key_Escape: view.a = view.b = null; break;
            default:
                if (ctrl && event.key === Qt.Key_C) win.copy();
                else if (ctrl && event.key === Qt.Key_A) win.pickAll();
                else event.accepted = false;
            }
        }

        Flickable {
            id: view
            anchors.fill: parent
            clip: true
            acceptedButtons: Qt.NoButton // the mouse selects words; the wheel and a finger scroll
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: Math.max(width, widest * zoom + 40); contentHeight: Math.max(height, end)

            // ---- Where each page lies
            property real zoom: 1 // screen dots for a point
            property string how: "best" // what the size follows when the window changes: "best", "wide", "page", or "" for a size of its own
            property int turn: 0
            readonly property var sizes: pdf.pages.map(p => turn % 2 ? { w: p.h, h: p.w } : { w: p.w, h: p.h })
            readonly property real widest: sizes.reduce((n, p) => Math.max(n, p.w), 1)
            readonly property int gap: 14
            readonly property var tops: { let y = gap; return sizes.map(p => { const at = y; y += p.h * zoom + gap; return at; }); }
            readonly property real end: sizes.length ? tops[tops.length - 1] + sizes[sizes.length - 1].h * zoom + gap : 0
            function at(y: real): int { let a = 0, b = tops.length - 1; while (a < b) { const m = (a + b + 1) >> 1; tops[m] <= y ? a = m : b = m - 1; } return Math.max(0, a); }
            readonly property int first: at(contentY)
            readonly property int last: at(contentY + height)
            readonly property int page: at(contentY + height * 0.4)
            function leftOf(n: int): real { return (contentWidth - sizes[n].w * zoom) / 2; }
            function picture(n: int): string { return "image://sheet/" + (n + 1) + win.file.split("/").map(encodeURIComponent).join("/"); }

            // ---- Moving and sizing
            function keep(x: real, y: real): void { contentX = Math.max(0, Math.min(contentWidth - width, x)); contentY = Math.max(0, Math.min(contentHeight - height, y)); }
            function by(y: real): void { glide.stop(); glide.to = Math.max(0, Math.min(contentHeight - height, (glide.running ? glide.to : contentY) + y)); glide.start(); }
            NumberAnimation { id: glide; target: view; property: "contentY"; duration: 130; easing.type: Easing.OutCubic }
            function showPage(n: int): void { glide.stop(); n = Math.max(0, Math.min(sizes.length - 1, n)); keep(contentX, tops[n] - gap); pill.wake(); }
            function wanted(): real {
                const wide = (width - 40) / widest, p = sizes[Math.min(page, sizes.length - 1)];
                return how === "wide" ? wide : how === "page" ? Math.min(wide, (height - 2 * gap) / p.h) : Math.min(wide, 1.55); // as wide as fits, but not larger than is pleasant to read
            }
            function fit(): void { if (sizes.length && how && width > 50) scaleTo(wanted(), width / 2, 0); }
            function size(way: string): void { const n = page; how = way; fit(); if (way === "page") showPage(n); }
            function scaleTo(z: real, x: real, y: real): void { // what lies under x, y in the window stays there
                if (!sizes.length) return;
                z = Math.max(0.15, Math.min(8, z));
                const n = at(contentY + y), dx = (contentX + x - leftOf(n)) / zoom, dy = (contentY + y - tops[n]) / zoom;
                zoom = z;
                keep(leftOf(n) + dx * zoom - x, tops[n] + dy * zoom - y);
            }
            function zoomTo(z: real): void { how = ""; scaleTo(z, width / 2, height / 2); }
            function zoomBy(f: real): void { zoomTo(zoom * f); }
            function turnBy(n: int): void { const p = page; turn = (turn + n + 4) % 4; fit(); showPage(p); }
            onWidthChanged: fit()
            onHeightChanged: if (how === "page") fit()
            onContentYChanged: pill.wake()
            // The pages are drawn anew for another size only when it stays.
            property real drawn: 1
            onZoomChanged: redraw.restart()
            Timer { id: redraw; interval: 140; onTriggered: view.drawn = view.zoom }

            // ---- What is selected: from one word to another, over as many pages as you like
            property var a: null
            property var b: null
            readonly property bool picked: a !== null && b !== null && a.word >= 0 && b.word >= 0
            readonly property bool straight: picked && (a.page < b.page || a.page === b.page && a.word <= b.word)
            readonly property var from: straight ? a : b
            readonly property var to: straight ? b : a
            function spot(x: real, y: real): var { // a place on the long sheet, as a page and a place in it
                const n = at(y), u = (x - leftOf(n)) / zoom, v = (y - tops[n]) / zoom, p = pdf.pages[n];
                return turn === 0 ? { page: n, x: u, y: v } : turn === 1 ? { page: n, x: v, y: p.h - u } : turn === 2 ? { page: n, x: p.w - u, y: p.h - v } : { page: n, x: p.w - v, y: u };
            }
            function showBox(n: int, box: rect): void {
                const p = pdf.pages[n], x = box.x + box.width / 2, y = box.y + box.height / 2;
                const [u, v] = turn === 0 ? [x, y] : turn === 1 ? [p.h - y, x] : turn === 2 ? [p.w - x, p.h - y] : [y, p.w - x];
                const at = Qt.point(leftOf(n) + u * zoom, tops[n] + v * zoom);
                glide.stop();
                keep(at.x < contentX + 30 || at.x > contentX + width - 30 ? at.x - width / 2 : contentX, at.y < contentY + 40 || at.y > contentY + height - 60 ? at.y - height * 0.4 : contentY);
            }

            MouseArea {
                width: view.contentWidth; height: view.contentHeight
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property string link
                property bool held: false
                preventStealing: held // or the window would go along
                cursorShape: link ? Qt.PointingHandCursor : over ? Qt.IBeamCursor : Qt.ArrowCursor
                property bool over: false
                function look(x: real, y: real): void { if (!win.ready) return; const s = view.spot(x, y); over = pdf.wordAt(s.page, s.x, s.y, false) >= 0; link = over ? pdf.linkAt(s.page, s.x, s.y) : ""; }
                onPressed: mouse => {
                    desk.forceActiveFocus();
                    if (!win.ready || mouse.button === Qt.RightButton) return;
                    const s = view.spot(mouse.x, mouse.y);
                    held = mouse.source === Qt.MouseEventNotSynthesized; // a finger scrolls
                    view.b = null; view.a = { page: s.page, word: pdf.wordAt(s.page, s.x, s.y, true) };
                }
                onPositionChanged: mouse => {
                    if (!pressed) { look(mouse.x, mouse.y); pill.wake(); return; }
                    if (!held || !view.a || !drag.far(mouse)) return;
                    const s = view.spot(mouse.x, mouse.y);
                    view.b = { page: s.page, word: pdf.wordAt(s.page, s.x, s.y, true) };
                    const y = mouse.y - view.contentY;
                    edge.by = y < 20 ? -14 : y > view.height - 20 ? 14 : 0;
                }
                QtObject { id: drag; property point from; function far(m: var): bool { return view.b !== null || Math.abs(m.x - from.x) + Math.abs(m.y - from.y) > 5; } }
                onPressedChanged: { if (pressed) drag.from = Qt.point(mouseX, mouseY); else edge.by = 0; }
                onReleased: held = false
                onDoubleClicked: mouse => { const s = view.spot(mouse.x, mouse.y), w = pdf.wordAt(s.page, s.x, s.y, false); if (w >= 0) { view.a = { page: s.page, word: w }; view.b = { page: s.page, word: w }; } }
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) { const p = mapToItem(menu, mouse.x, mouse.y); menu.show(win.acts(), p.x, p.y); }
                    else if (link && !view.picked) Computer.start(["xdg-open", link]);
                }
                Timer { id: edge; property int by: 0; interval: 16; repeat: true; running: by !== 0; onTriggered: view.keep(view.contentX, view.contentY + by) }
                onWheel: wheel => {
                    if (!(wheel.modifiers & Qt.ControlModifier)) { wheel.accepted = false; return; }
                    view.how = "";
                    view.scaleTo(view.zoom * Math.pow(1.0015, wheel.angleDelta.y), wheel.x - view.contentX, wheel.y - view.contentY);
                }
            }
            PinchHandler {
                target: null
                property real before: 1
                onActiveChanged: { before = 1; if (active) view.how = ""; }
                onActiveScaleChanged: { const p = centroid.position; view.scaleTo(view.zoom * activeScale / before, p.x - view.contentX, p.y - view.contentY); before = activeScale; }
            }

            // Only as many sheets as can be seen, and one more at each end. Each keeps its page for as long as that is in sight.
            Repeater {
                id: pool
                model: { let most = 1; const s = view.sizes; if (!s.length) return 0; const low = s.reduce((n, p) => Math.min(n, p.h), 1e9) * view.drawn + view.gap; return Math.min(s.length, Math.ceil(view.height / low) + 4); }
                Item {
                    id: sheet
                    required property int index
                    readonly property int low: Math.max(0, view.first - 1)
                    readonly property int page: low + ((index - low) % pool.count + pool.count) % pool.count
                    readonly property bool used: page < view.sizes.length && page <= view.last + 1
                    readonly property var p: pdf.pages[page] ?? ({ w: 1, h: 1 })
                    readonly property var s: view.sizes[page] ?? p
                    visible: used
                    x: used ? Math.round(view.leftOf(page)) : 0; y: used ? Math.round(view.tops[page]) : 0
                    width: Math.round(s.w * view.zoom); height: Math.round(s.h * view.zoom)
                    RectangularShadow { anchors.fill: parent; offset.y: 4; radius: 2; blur: 16; color: Qt.rgba(0, 24 / 255, 70 / 255, 0.30) }
                    Rectangle { anchors.fill: parent; radius: 2; color: "white" }
                    Item {
                        anchors.centerIn: parent
                        width: sheet.p.w * view.zoom; height: sheet.p.h * view.zoom
                        rotation: view.turn * 90
                        Image {
                            id: drawing
                            property string shown // the page that it shows now
                            anchors.fill: parent
                            asynchronous: true; cache: false; retainWhileLoading: true
                            visible: shown === source.toString() && shown !== ""
                            source: sheet.used ? view.picture(sheet.page) : ""
                            sourceSize.width: Math.min(4000, Math.round(sheet.p.w * view.drawn * win.dots))
                            onStatusChanged: if (status === Image.Ready) shown = source.toString()
                        }
                        Repeater { // found
                            model: sheet.used ? find.onPages[sheet.page] ?? [] : []
                            Item {
                                id: mark
                                required property var modelData
                                readonly property bool now: modelData.n === find.at
                                Repeater {
                                    model: mark.modelData.boxes
                                    Rectangle { required property var modelData; x: modelData.x * view.zoom - 1; y: modelData.y * view.zoom - 1; width: modelData.width * view.zoom + 2; height: modelData.height * view.zoom + 2; radius: 3; color: mark.now ? Qt.rgba(1, 0.62, 0.1, 0.5) : Qt.rgba(1, 0.86, 0.2, 0.38) }
                                }
                            }
                        }
                        Repeater { // selected
                            model: view.picked && sheet.used && sheet.page >= view.from.page && sheet.page <= view.to.page ? pdf.boxes(sheet.page, sheet.page === view.from.page ? view.from.word : 0, sheet.page === view.to.page ? view.to.word : 1e6) : []
                            Rectangle { required property var modelData; x: modelData.x * view.zoom - 1; y: modelData.y * view.zoom - 1; width: modelData.width * view.zoom + 2; height: modelData.height * view.zoom + 2; radius: 3; color: Qt.rgba(47 / 255, 151 / 255, 228 / 255, 0.34) }
                        }
                    }
                }
            }
        }
        ScrollMark { view: view }

        // ---- The page you are at. It fades when nothing moves, and a press lets you type another.
        Rectangle {
            id: pill
            property bool typing: false
            function wake(): void { if (!win.ready || pdf.pages.length < 2) return; opacity = 1; sleep.restart(); }
            function ask(): void { typing = true; opacity = 1; where.text = view.page + 1; where.forceActiveFocus(); where.selectAll(); }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
            width: says.implicitWidth + 30; height: 30; radius: 15
            opacity: 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            color: Tone.night ? "#e62a3442" : "#e6123a5c"
            Timer { id: sleep; interval: 1600; onTriggered: if (!pill.typing && !press.containsMouse) pill.opacity = 0; else restart() }
            Row {
                id: says
                anchors.centerIn: parent
                PageText { visible: !pill.typing; color: "white"; wrapMode: Text.NoWrap; font.weight: Font.DemiBold; text: view.page + 1 }
                TextInput {
                    id: where
                    visible: pill.typing
                    color: "white"; selectionColor: "#2f97e4"; selectedTextColor: "white"
                    font { family: "Inter Variable"; pointSize: 9.75 * Tone.text; weight: Font.DemiBold }
                    validator: IntValidator { bottom: 1; top: 99999 }
                    onAccepted: { view.showPage(Number(text) - 1); desk.forceActiveFocus(); }
                    Keys.onEscapePressed: desk.forceActiveFocus()
                    onActiveFocusChanged: if (!activeFocus) { pill.typing = false; sleep.restart(); }
                }
                PageText { color: "white"; wrapMode: Text.NoWrap; text: " of " + pdf.pages.length }
            }
            MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; enabled: !pill.typing; cursorShape: Qt.PointingHandCursor; onClicked: pill.ask() }
        }

        // ---- Locked, or not to be opened
        Column {
            visible: pdf.how === "locked" || pdf.how === "wrong" || pdf.how === "bad"
            anchors.centerIn: parent
            width: Math.min(300, parent.width - 40)
            spacing: 12
            PageText { width: parent.width; horizontalAlignment: Text.AlignHCenter; size: 16; strong: true; text: pdf.how === "bad" ? "This file cannot be opened" : "This document is locked" }
            Field { id: word; visible: pdf.how !== "bad"; width: parent.width; height: 34; onPage: true; path: ""; secret: true; hint: "Password"; onAccepted: if (text) pdf.open(win.file, text) }
            PageText { visible: pdf.how === "wrong"; width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Tone.wrong; text: "That is not the right one." }
            PageButton { visible: pdf.how !== "bad"; anchors.horizontalCenter: parent.horizontalCenter; height: 32; blue: true; name: "Open"; enabled: word.text !== ""; onUsed: pdf.open(win.file, word.text) }
        }
    }
    Acts { id: menu; parent: win.contentItem }
}
