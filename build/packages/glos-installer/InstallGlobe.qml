import QtQuick
import Quickshell.Io
import GlOS

// A globe to find the time zone on. Drag it to turn it, roll the wheel or pinch to come closer, click a country to choose it.
// In a country with more than one clock, the city nearest to the click counts.
Item {
    id: globe
    property var zones: [] // { value, name, land, code, lat, lon }
    property string value
    signal picked(string value)

    readonly property var zone: zones.find(z => z.value === value) ?? null
    property real lon: 40 // the place in the middle, in degrees
    property real lat: 20
    property real zoom: 1
    readonly property real side: Math.min(width, height - 24, 420)
    readonly property real ray: side / 2 - 10
    onZoneChanged: if (zone) turn(zone.lat, zone.lon)
    Component.onCompleted: if (zone) { lat = middle(zone.lat); lon = zone.lon; } else hello.start()
    NumberAnimation { id: hello; target: globe; property: "lon"; from: -80; to: 40; duration: 1600; easing.type: Easing.OutCubic }

    function middle(lat: real): real { return Math.max(-70, Math.min(70, lat)) }
    function turn(toLat: real, toLon: real): void {
        hello.stop(); glide.stop();
        toLon = lon + ((toLon - lon) % 360 + 540) % 360 - 180; // the short way round
        goLat.to = middle(toLat); goLon.to = toLon;
        go.restart();
    }
    ParallelAnimation {
        id: go
        NumberAnimation { id: goLat; target: globe; property: "lat"; duration: 700; easing.type: Easing.InOutCubic }
        NumberAnimation { id: goLon; target: globe; property: "lon"; duration: 700; easing.type: Easing.InOutCubic }
    }

    // ---- The map to look countries up in: see globe-map.py
    property var codes: []
    property var lines: []
    FileView {
        path: Qt.resolvedUrl("globe/globe-ids.txt").toString().replace("file://", "")
        blockLoading: true
        onLoaded: { const all = text().split("\n"); globe.codes = all[0].split(","); globe.lines = all.slice(1); }
    }
    function number(lat: real, lon: real): int { // of the country there, 0 for the sea
        const line = lines[Math.max(0, Math.min(719, Math.floor((90 - lat) * 4)))] ?? "";
        let left = Math.floor(((lon + 180) % 360 + 360) % 360 * 4);
        for (const part of line.split(",")) {
            const [n, many] = part.split("*");
            left -= Number(many);
            if (left < 0) return Number(n);
        }
        return 0;
    }
    // The country at or right beside a place, so small islands can be hit too.
    function near(lat: real, lon: real): int {
        const reach = 1.6 / zoom, wide = reach / Math.max(0.2, Math.cos(lat * Math.PI / 180));
        for (const far of [0, 0.35, 0.7, 1])
            for (let i = 0; i < (far ? 8 : 1); i++) {
                const n = number(lat + far * reach * Math.sin(i * Math.PI / 4), lon + far * wide * Math.cos(i * Math.PI / 4));
                if (n) return n;
            }
        return 0;
    }
    // The system's list has one place for each clock, which is too few for large countries. globe-more.json adds well-known
    // cities to those, and names the clocks of a county or two, which are only found by typing.
    property var more: ({ more: {}, minor: [] })
    FileView {
        path: Qt.resolvedUrl("globe/globe-more.json").toString().replace("file://", "")
        blockLoading: true
        onLoaded: globe.more = JSON.parse(text())
    }
    readonly property var places: { // by country: { zone, lat, lon }
        const all = {};
        for (const z of zones) if (!more.minor.includes(z.value)) (all[z.code] = all[z.code] ?? []).push({ zone: z, lat: z.lat, lon: z.lon }, ...(more.more[z.value] ?? []).map(p => ({ zone: z, lat: p[0], lon: p[1] })));
        return all;
    }
    function city(lat: real, lon: real, n: int): var {
        const k = Math.cos(lat * Math.PI / 180);
        let best = null, least = 1e9;
        for (const p of places[codes[n]] ?? [].concat(...Object.values(places))) {
            const far = Math.hypot((((p.lon - lon) % 360 + 540) % 360 - 180) * k, p.lat - lat);
            if (far < least) { least = far; best = p.zone; }
        }
        return best;
    }
    function at(x: real, y: real): var { // the place on earth under a point of this item, or null beside the ball
        const a = (x - ball.x - side / 2) / ray, b = -(y - ball.y - side / 2) / ray;
        if (a * a + b * b > 1) return null;
        const px = a / zoom, py = b / zoom, pz = Math.sqrt(1 - px * px - py * py), t = lat * Math.PI / 180;
        return { lat: Math.asin(py * Math.cos(t) + pz * Math.sin(t)) * 180 / Math.PI, lon: lon + Math.atan2(px, pz * Math.cos(t) - py * Math.sin(t)) * 180 / Math.PI };
    }

    ShaderEffect {
        id: ball
        x: (globe.width - globe.side) / 2; y: 0
        width: globe.side; height: globe.side
        property real size: globe.side
        property vector2d look: Qt.vector2d(globe.lon * Math.PI / 180, globe.lat * Math.PI / 180)
        property real zoom: globe.zoom
        property real picked: globe.zone ? Math.max(0, globe.codes.indexOf(globe.zone.code)) : 0
        property real under: hand.country
        property real night: Tone.night ? 1 : 0
        property var land: Image { source: "globe/globe-land.png" }
        property var ids: Image { source: "globe/globe-ids.png"; smooth: false }
        fragmentShader: "globe/globe.frag.qsb"
    }
    // The chosen city.
    Rectangle {
        readonly property real t: globe.lat * Math.PI / 180
        readonly property real p: (globe.zone?.lat ?? 0) * Math.PI / 180
        readonly property real l: ((globe.zone?.lon ?? 0) - globe.lon) * Math.PI / 180
        readonly property real a: Math.cos(p) * Math.sin(l) * globe.zoom
        readonly property real b: (Math.sin(p) * Math.cos(t) - Math.cos(p) * Math.cos(l) * Math.sin(t)) * globe.zoom
        visible: globe.zone !== null && a * a + b * b < 0.98 && Math.sin(p) * Math.sin(t) + Math.cos(p) * Math.cos(l) * Math.cos(t) > 0
        x: ball.x + globe.side / 2 + a * globe.ray - 5; y: ball.y + globe.side / 2 - b * globe.ray - 5
        width: 10; height: 10; radius: 5
        color: "white"
        border { width: 2.5; color: "#0b5cb0" }
    }

    MouseArea {
        id: hand
        anchors.fill: ball
        hoverEnabled: true
        preventStealing: true
        property point last
        property real moved: 0
        property point tip // where the pointer is
        property bool looks: false // it moved since the last choice, so its country counts
        readonly property var spot: looks && !pressed && !go.running && !glide.running && !hello.running ? globe.at(tip.x, tip.y) : null
        readonly property int country: spot ? globe.near(spot.lat, spot.lon) : 0
        cursorShape: moved > 4 && pressed ? Qt.ClosedHandCursor : country ? Qt.PointingHandCursor : Qt.OpenHandCursor
        Accessible.role: Accessible.Graphic
        Accessible.name: "Globe. A city can also be typed above it."
        onExited: looks = false
        onPressed: mouse => { hello.stop(); go.stop(); glide.stop(); glide.x = glide.y = 0; glide.when = Date.now(); last = Qt.point(mouse.x, mouse.y); moved = 0; }
        onPositionChanged: mouse => {
            if (pressed && !pinch.active) {
                const dx = mouse.x - last.x, dy = mouse.y - last.y, k = 180 / Math.PI / globe.ray / globe.zoom;
                last = Qt.point(mouse.x, mouse.y);
                moved += Math.abs(dx) + Math.abs(dy);
                if (moved <= 4) return;
                globe.lon -= dx * k;
                globe.lat = Math.max(-85, Math.min(85, globe.lat + dy * k));
                const now = Date.now(), time = Math.max(0.004, (now - glide.when) / 1000);
                glide.x = glide.x * 0.4 - dx * k / time * 0.6; glide.y = glide.y * 0.4 + dy * k / time * 0.6; glide.when = now;
            }
            tip = Qt.point(mouse.x + ball.x, mouse.y + ball.y); looks = true;
        }
        onReleased: if (moved > 4 && Date.now() - glide.when < 60) glide.start()
        onClicked: mouse => {
            if (moved > 4) return;
            const spot = globe.at(mouse.x + ball.x, mouse.y + ball.y), n = spot ? globe.near(spot.lat, spot.lon) : 0;
            const city = n ? globe.city(spot.lat, spot.lon, n) : null;
            if (city) { looks = false; globe.picked(city.value); }
        }
        onWheel: wheel => { // the place under the pointer stays there
            hello.stop(); go.stop(); glide.stop();
            const x = wheel.x + ball.x, y = wheel.y + ball.y, was = globe.at(x, y);
            globe.zoom = Math.max(1, Math.min(6, globe.zoom * Math.pow(1.0025, wheel.angleDelta.y || wheel.pixelDelta.y * 4)));
            const is = globe.at(x, y);
            if (was && is && globe.zoom > 1) { globe.lon += ((was.lon - is.lon) % 360 + 540) % 360 - 180; globe.lat = Math.max(-85, Math.min(85, globe.lat + was.lat - is.lat)); }
        }
    }
    PinchHandler {
        id: pinch
        target: null
        property real before: 1
        onActiveChanged: if (active) { before = globe.zoom; hand.moved = 99; }
        onActiveScaleChanged: if (active) globe.zoom = Math.max(1, Math.min(6, before * activeScale))
    }
    // It rolls on a little after a push.
    FrameAnimation {
        id: glide
        property real x: 0 // degrees a second
        property real y: 0
        property real when: 0
        onTriggered: {
            const keep = Math.pow(0.01, frameTime), step = Math.min(frameTime, 0.05);
            globe.lon += x * step; globe.lat = Math.max(-85, Math.min(85, globe.lat + y * step));
            x *= keep; y *= keep;
            if (Math.abs(x) + Math.abs(y) < 1) stop();
        }
    }

    // What the pointer is on, or else what is chosen.
    PageText {
        readonly property var there: hand.country ? globe.city(hand.spot.lat, hand.spot.lon, hand.country) : globe.zone
        y: globe.side + 1; width: parent.width; height: 22
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.NoWrap; elide: Text.ElideRight
        size: 14; strong: there === globe.zone
        text: there ? there.name + ", " + there.land : ""
    }
}
