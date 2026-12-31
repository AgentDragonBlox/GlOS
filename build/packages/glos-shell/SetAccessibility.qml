import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Help with seeing, hearing and using the keys.
SetPage {
    id: page
    title: "Accessibility"
    help: "Easier to see, hear and use. Windows + U opens this page."
    function tell(lua: string): void { Quickshell.execDetached(["hyprctl", "eval", lua]) }
    property real near: 1 // how much the magnifier shows larger
    Process {
        id: look
        running: true
        command: ["hyprctl", "getoption", "cursor:zoom_factor", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { page.near = JSON.parse(text).float ?? 1; } catch (e) {} } }
    }
    Timer { interval: 700; repeat: true; running: page.visible; onTriggered: look.running = true }

    SetGroup {
        title: "See"
        SetRow {
            name: "Magnifier"
            help: "Windows with + and \u2212, or with the mouse wheel."
            PageButton { name: "\u2212"; visible: page.near > 1.05; onUsed: page.tell("glos_zoom(-1)") }
            PageButton { name: "+"; visible: page.near > 1.05; onUsed: page.tell("glos_zoom(1)") }
            Flip { name: "Magnifier"; on: page.near > 1.05; onUsed: { page.tell(on ? "glos_zoom(0)" : "glos_zoom(1) glos_zoom(1)"); look.running = true; } }
        }
        SetRow { name: "Text size"; help: "Now " + (Settings.all.textSize ?? 100) + "%."; PageButton { name: "Change"; onUsed: page.lead("Display") } }
        SetRow {
            name: "Easier to read"; help: "Almost no see-through glass."
            Flip {
                name: "Easier to read"
                on: (Settings.all.strength ?? 50) >= 100
                onUsed: { if (on) Settings.set("strength", Settings.all.strengthBefore ?? 50); else { Settings.set("strengthBefore", Settings.all.strength ?? 50); Settings.set("strength", 100); } }
            }
        }
        SetRow { name: "Pointer size"; Choice { name: "Pointer size"; options: [{ value: 24, name: "Normal" }, { value: 40, name: "Large" }, { value: 64, name: "Very large" }]; value: Settings.all.pointerSize ?? 24; onPicked: v => Settings.set("pointerSize", v) } }
        SetRow {
            name: "Colours"
            help: ({ red: "Reds are easier to tell from greens.", green: "Greens are easier to tell from reds.", blue: "Blues are easier to tell from yellows.", grey: "Everything is grey.", turned: "Light and dark change places." })[Settings.all.colours ?? ""] ?? "As they are."
            PageButton { name: "Change"; onUsed: colours.open = true }
        }
    }
    SetGroup {
        title: "Hear"
        SetRow { name: "Read what you select"; help: "Select words in any app and press Windows + A. Once more stops it."; PageButton { name: "Try it"; onUsed: Quickshell.execDetached(["spd-say", "-r", String(Settings.all.aloudSpeed ?? 0), "This is how GlOS reads to you."]) } }
        SetRow { name: "Read the screen aloud"; help: "Says what you are on, for people who cannot see it."; Flip { name: "Read the screen aloud"; on: Settings.all.reads ?? false; onUsed: Settings.set("reads", !on) } }
        SetRow { name: "How fast it speaks"; Choice { name: "How fast it speaks"; options: [{ value: -40, name: "Slow" }, { value: 0, name: "Normal" }, { value: 40, name: "Fast" }]; value: Settings.all.aloudSpeed ?? 0; onPicked: v => Settings.set("aloudSpeed", v) } }
        SetRow { name: "Flash for messages"; help: "The screen lights up when a message comes."; Flip { name: "Flash for messages"; on: Settings.all.flashes ?? false; onUsed: Settings.set("flashes", !on) } }
    }
    SetGroup {
        title: "Use"
        SetRow { name: "One key after another"; help: "Press Shift, Ctrl, Alt or Windows, let go, then press the other key."; Flip { name: "One key after another"; on: Settings.all.stickyKeys ?? false; onUsed: Settings.set("stickyKeys", !on) } }
        SetRow { name: "Held keys"; help: "What happens when a key is held down."; Choice { name: "Held keys"; options: [{ value: "", name: "Repeat" }, { value: "slow", name: "Slowly" }, { value: "off", name: "Once" }]; value: Settings.all.heldKeys ?? ""; onPicked: v => Settings.set("heldKeys", v) } }
        SetRow { name: "Keyboard on the screen"; PageButton { name: "Change"; onUsed: page.lead("Devices") } }
        SetRow { name: "Less movement"; help: "Windows and menus appear at once."; Flip { name: "Less movement"; on: Settings.all.lessMotion ?? false; onUsed: Settings.set("lessMotion", !on) } }
    }
    SetChooser {
        id: colours; page: page; title: "Colours"; none: ""
        rows: [{ value: "", name: "As they are", note: "" }, { value: "red", name: "Red is hard to see", note: "" }, { value: "green", name: "Green is hard to see", note: "" }, { value: "blue", name: "Blue is hard to see", note: "" }, { value: "grey", name: "Grey", note: "" }, { value: "turned", name: "Light and dark changed round", note: "" }]
        value: Settings.all.colours ?? ""
        onPicked: value => Settings.set("colours", value)
    }
}
