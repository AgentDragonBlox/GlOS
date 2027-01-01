import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// The clock: where in the world it is, which a globe shows, and whether it sets itself.
SetPage {
    id: page
    title: "Time"
    help: "The clock and the date."

    property string zone: ""
    property bool auto: true
    property bool synced: false
    property string wrong: ""
    property bool byHand: false
    property var zones: [] // { value, name, land, note, code, lat, lon }
    readonly property var place: zones.find(z => z.value === zone) ?? null

    function angle(place: string, part: int): real { // "+5130-00007" or "+404251-0740023": degrees, minutes and maybe seconds
        const s = (place ?? "").match(/[+-]\d+/g)?.[part] ?? "+0", n = s.slice(1), d = n.length - (n.length > 5 ? 4 : 2);
        return (s[0] === "-" ? -1 : 1) * (Number(n.slice(0, d)) + Number(n.slice(d, d + 2)) / 60);
    }
    Process { // the first list has one place for each clock, the second more cities that share a clock with one of those
        running: true
        command: ["awk", "-F\t", "FILENAME ~ /iso3166/ { if ($1 !~ /^#/) land[$1] = $2; next } !/^#/ && !seen[$3]++ { split($1, c, \",\"); print $3 \"\\t\" land[c[1]] \"\\t\" c[1] \"\\t\" $2 }", "/usr/share/zoneinfo/iso3166.tab", "/usr/share/zoneinfo/zone1970.tab", "/usr/share/zoneinfo/zone.tab"]
        stdout: StdioCollector {
            onStreamFinished: page.zones = text.split("\n").filter(l => l).map(l => l.split("\t")).map(l => ({ value: l[0], name: l[0].split("/").pop().replace(/_/g, " "), land: l[1], note: l[1], code: l[2], lat: page.angle(l[3], 0), lon: page.angle(l[3], 1) })).sort((a, b) => a.name.localeCompare(b.name))
        }
    }
    Process {
        id: look
        running: true
        command: ["timedatectl", "show", "-p", "Timezone", "-p", "NTP", "-p", "NTPSynchronized"]
        stdout: StdioCollector {
            onStreamFinished: {
                const is = {};
                for (const l of text.trim().split("\n")) { const [name, value] = l.split("="); is[name] = value; }
                if (page.zone && page.zone !== is.Timezone) page.tell();
                page.zone = is.Timezone ?? ""; page.auto = is.NTP === "yes"; page.synced = is.NTPSynchronized === "yes";
                Date.timeZoneUpdated();
                tick.now = new Date();
            }
        }
    }
    Timer { interval: 5000; repeat: true; running: page.visible; onTriggered: look.running = true }
    Timer {
        id: tick
        property date now: new Date()
        property date then: now
        onNowChanged: { if (Math.abs(now - then) > 20000) page.tell(); then = now } // the clock was set
        interval: 1000; repeat: true; running: page.visible
        onTriggered: now = new Date()
    }
    Process {
        id: work
        stderr: StdioCollector { id: said }
        onExited: code => { page.wrong = code === 0 || code === 126 || code === 127 ? "" : said.text.trim().split("\n").pop() || "That did not work."; if (code === 0) page.byHand = false; look.running = true; }
    }
    function tell(): void { Quickshell.execDetached(["qs", "-p", "/usr/share/glos/shell", "ipc", "call", "desk", "moved"]) } // the clock in the taskbar looks only once a minute
    function move(to: string): void { if (!work.running && to !== zone) { zone = to; work.command = ["timedatectl", "--no-ask-password", "set-timezone", to]; work.running = true; } }
    function admin(...words): void { if (!work.running) { work.command = ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "time", ...words]; work.running = true; } }

    SetGroup {
        title: "Where you are"
        Item {
            id: earth
            readonly property bool narrow: width < 470
            width: parent.width; height: narrow ? 400 : 272
            Globe {
                x: earth.narrow ? (earth.width - width) / 2 : 0; y: 12
                width: 250; height: 250
                zones: page.zones; value: page.zone
                onPicked: value => page.move(value)
            }
            Column {
                x: earth.narrow ? 0 : 280; y: earth.narrow ? 282 : (parent.height - height) / 2
                width: parent.width - x
                spacing: 2
                PageText { width: parent.width; size: earth.narrow ? 34 : 46; font.weight: Font.Light; font.letterSpacing: -1; text: When.time(tick.now) }
                PageText { width: parent.width; size: 15; strong: true; text: Qt.formatDate(tick.now, "dddd d MMMM yyyy") }
                Item { width: 1; height: 8 }
                PageButton { name: "Find a city"; onUsed: cities.open = true }
            }
        }
    }
    SetGroup {
        SetRow { name: "Set by itself"; help: page.auto ? (page.synced ? "The clock is right, from the internet." : "Waiting for the internet.") : "You set the clock yourself."; Flip { name: "Set by itself"; on: page.auto; enabled: !work.running; onUsed: page.admin(on ? "hand" : "auto") } }
        SetRow {
            visible: !page.auto
            name: "Date and time"
            help: page.wrong
            bad: true
            Field { id: day; visible: page.byHand; width: 118; onPage: true; path: ""; hint: "2027-01-31"; onAccepted: save.used() }
            Field { id: hour; visible: page.byHand; width: When.twelve ? 96 : 78; onPage: true; path: ""; hint: When.twelve ? "2:05 PM" : "14:05"; onAccepted: save.used() }
            PageButton {
                id: save
                blue: page.byHand
                name: page.byHand ? "Set" : "Change"
                readonly property string clock: { // 2:05 PM is 14:05
                    const m = /^(\d\d?):(\d\d) *(?:([ap])\.?m\.?)?$/i.exec(hour.text.trim());
                    if (!m || m[3] && (m[1] < 1 || m[1] > 12)) return "";
                    return (m[3] ? m[1] % 12 + (/p/i.test(m[3]) ? 12 : 0) : m[1]) + ":" + m[2];
                }
                enabled: !page.byHand || /^\d{4}-\d\d?-\d\d?$/.test(day.text.trim()) && clock !== ""
                onUsed: {
                    if (page.byHand) { page.admin("hand", day.text.trim(), clock); return; }
                    day.text = Qt.formatDate(new Date(), "yyyy-MM-dd"); hour.text = When.time(new Date());
                    page.byHand = true;
                }
            }
        }
        SetRow { name: "Clock format"; Choice { name: "Clock format"; options: [{ value: true, name: "12-hour" }, { value: false, name: "24-hour" }]; value: When.twelve; onPicked: v => Settings.set("clock12", v) } }
        SetRow { name: "Date format"; help: "On the taskbar."; Choice { name: "Date format"; options: [{ value: "", name: "Words" }, { value: "dd/MM/yyyy", name: "DD/MM/YYYY" }, { value: "MM/dd/yyyy", name: "MM/DD/YYYY" }]; value: Settings.all.dateFormat ?? ""; onPicked: v => Settings.set("dateFormat", v) } }
    }
    SetChooser { id: cities; page: page; title: "Find a city"; none: "No city by that name."; rows: page.zones; value: page.zone; onPicked: value => page.move(value) }
}
