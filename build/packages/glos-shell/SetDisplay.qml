import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

SetPage {
    id: page
    title: "Display"
    help: "What your screen shows, and how large."
    readonly property int text: Settings.all.textSize ?? 100
    readonly property real size: Settings.all.screenSize ?? 1
    readonly property string mode: Settings.all.screenMode ?? ""
    property var screen: null
    property var before: null // what to go back to if the person cannot see the new one
    property int seconds: 0

    function look(): void { monitor.running = true }
    Process {
        id: monitor
        running: true
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { page.screen = JSON.parse(text).find(m => m.focused) ?? JSON.parse(text)[0]; } catch (e) {} } }
    }
    // The speeds this screen can do at the size it has now.
    readonly property var speeds: !screen ? [] : [...new Map(screen.availableModes.map(m => /^(\d+x\d+)@([\d.]+)Hz$/.exec(m)).filter(m => m && m[1] === screen.width + "x" + screen.height).map(m => [Math.round(m[2]), m[1] + "@" + m[2]])).entries()].sort((a, b) => a[0] - b[0])
    function change(key: string, value: var): void {
        if (!before) before = { screenSize: size, screenMode: mode || (screen ? `${screen.width}x${screen.height}@${screen.refreshRate.toFixed(2)}` : "") };
        Settings.set("screenTry", [before.screenSize, before.screenMode, Math.round(Date.now() / 1000) + 18].join("|")); // the desktop takes it back if this window cannot
        Settings.set(key, value);
        seconds = 15;
        later.restart();
    }
    function keep(): void { before = null; seconds = 0; Settings.set("screenTry", "") }
    function undo(): void { if (!before) return; Settings.set("screenSize", before.screenSize); Settings.set("screenMode", before.screenMode); keep(); later.restart(); }
    Timer { interval: 1000; repeat: true; running: page.before !== null; onTriggered: if (--page.seconds <= 0) page.undo() }
    Timer { id: later; interval: 900; onTriggered: page.look() }
    Component.onDestruction: undo()

    Rectangle {
        width: parent.width; height: Math.max(92, sample.height + 24)
        radius: 13
        color: Tone.card
        Image { x: 18; anchors.verticalCenter: parent.verticalCenter; width: 77; height: 72; source: "icons/set-screen.png"; sourceSize: Qt.size(160, 150) }
        Column {
            id: sample
            x: 113; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 18
            PageText { width: parent.width; strong: true; text: "Text looks like this" }
            PageText { width: parent.width; text: "In Settings, web pages and most apps." }
        }
    }
    SetGroup {
        visible: page.before !== null
        SetRow { name: "Keep this?"; help: "It goes back by itself in " + page.seconds + (page.seconds === 1 ? " second." : " seconds."); PageButton { name: "Go back"; onUsed: page.undo() } PageButton { blue: true; name: "Keep"; onUsed: page.keep() } }
    }
    SetGroup {
        SetRow { name: "Text size"; Range { name: "Text size"; width: page.width < 440 ? 150 : 262; value: (page.text - 80) / 0.7; now: page.text + "%"; step: 5 / 0.7; onMoved: v => Settings.set("textSize", Math.round((80 + v * 0.7) / 5) * 5) } }
        SetRow { name: "Size of everything"; help: "Text, buttons and pictures together."; Choice { name: "Size of everything"; options: [{ value: 0.75, name: "Small" }, { value: 1, name: "Normal" }, { value: 1.125, name: "Large" }]; value: page.size; onPicked: v => { if (v !== page.size) page.change("screenSize", v) } } }
    }
    SetGroup {
        SetRow { name: "Brightness"; Range { name: "Brightness"; width: page.width < 440 ? 150 : 262; value: Machine.brightness; now: Machine.brightness + "%"; onMoved: v => Machine.setBrightness(v) } }
        SetRow { name: "Night light"; help: "Warmer colours, easier on your eyes."; Flip { name: "Night light"; on: Machine.warm; onUsed: Settings.set("nightLight", !on) } }
    }
    SetGroup {
        visible: Fold.touch
        SetRow { name: "Turn the picture"; help: Fold.turn !== "auto" ? "It stays like this." : "It follows how you hold the computer."; Choice { name: "Turn the picture"; options: [{ value: "auto", name: "By itself" }, { value: "0", name: "Wide" }, { value: "1", name: "Upright" }]; value: Fold.turn === "2" ? "0" : Fold.turn === "3" ? "1" : Fold.turn; onPicked: v => Settings.set("turn", v === "1" && Fold.way === 3 ? "3" : v === "0" && Fold.way === 2 ? "2" : v) } }
    }
    SetGroup {
        visible: page.speeds.length > 1
        SetRow { name: "Smoothness"; help: "A lower number saves battery."; Choice { name: "Smoothness"; options: page.speeds.slice(-4).map(s => ({ value: s[0], name: s[0] + " Hz" })); value: Math.round(page.screen?.refreshRate ?? 0); onPicked: v => page.change("screenMode", page.speeds.find(s => s[0] === v)[1]) } }
    }
}
