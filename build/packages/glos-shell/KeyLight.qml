pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The light under the keys, if this keyboard has one. Many have only two or three steps. The computer itself remembers it.
Singleton {
    id: light
    property string device: ""
    property int most: 0
    property int step: 0
    readonly property bool here: most > 0
    readonly property int share: here ? Math.round(step / most * 100) : 0
    readonly property string now: step === 0 ? "Off" : most === 1 ? "On" : most === 2 ? ["", "Low", "High"][step] : share + "%"
    signal changed() // by somebody, and not by a look at it

    function set(value: int): void {
        const v = Math.max(0, Math.min(most, value));
        if (!here) return;
        own.restart();
        if (v !== step) { step = v; changed(); }
        if (!pace.running) pace.start();
    }
    function go(way: int): void { set(step + way * Math.max(1, Math.round(most / 10))) } // for the keys
    function turn(): void { set(step >= most ? 0 : step + Math.max(1, Math.round(most / 4))) } // keyboards with one key for it

    Timer { id: pace; interval: 40; onTriggered: Quickshell.execDetached(["brightnessctl", "-q", "-c", "leds", "-d", light.device, "set", String(light.step)]) }
    Timer { id: own; interval: 500 }
    Timer { id: soon; interval: 60; onTriggered: { look.told = true; look.running = true; } }
    // Some keyboards change it themselves, and only say so.
    FileView { path: light.device ? `/sys/class/leds/${light.device}/brightness` : ""; watchChanges: true; printErrors: false; onFileChanged: if (!own.running) soon.restart() }
    FileView { path: light.device ? `/sys/class/leds/${light.device}/brightness_hw_changed` : ""; watchChanges: true; printErrors: false; onFileChanged: soon.restart() }
    Process {
        id: look
        property bool told: false
        running: true
        command: ["sh", "-c", 'cd /sys/class/leds && for d in *kbd_backlight* *kbd_zoned_backlight*; do [ -r "$d/max_brightness" ] && echo "$d $(cat "$d/brightness") $(cat "$d/max_brightness")" && exit; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const [name, step, most] = text.trim().split(" "), told = look.told;
                look.told = false;
                light.device = name; light.most = Number(most) || 0;
                if (own.running || Number(step) === light.step) return;
                light.step = Number(step) || 0;
                if (told) light.changed();
            }
        }
    }
}
