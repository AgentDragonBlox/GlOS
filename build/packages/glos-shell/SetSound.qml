import GlOS
import QtQuick

SetPage {
    id: page
    title: "Sound"
    help: Machine.speakers.length ? "Pick where sound plays, and how loud." : "No speakers or headphones were found."
    Grid {
        id: cards
        width: parent.width
        visible: Machine.speakers.length > 0
        columns: Math.min(3, Math.max(1, Machine.speakers.length))
        spacing: 10
        Repeater {
            model: Machine.speakers
            SetCard {
                required property var modelData
                readonly property bool head: /head|bluez|buds/i.test((modelData.name ?? "") + (modelData.description ?? ""))
                width: (cards.width - (cards.columns - 1) * 10) / cards.columns
                kind: head ? "phones" : "box"
                // The maker's name for it says little, unless there are two of a kind.
                readonly property string plain: head ? "Headphones" : /hdmi|displayport/i.test(modelData.name + modelData.description) ? "Screen" : "Speakers"
                name: (modelData.name ?? "").startsWith("bluez") || Machine.speakers.length > 2 ? Machine.nameOf(modelData) : plain
                under: (modelData.name ?? "").startsWith("bluez") ? "Bluetooth" : /hdmi|displayport/i.test(modelData.name + modelData.description) ? "On your screen" : /usb/i.test(modelData.name) ? "USB" : "Built in"
                chosen: Machine.speaker === modelData
                onUsed: Machine.playThrough(modelData)
            }
        }
    }
    SetGroup {
        SetRow { visible: Machine.speaker !== null; name: "Volume"; Range { name: "Volume"; width: page.width < 440 ? 150 : 262; opacity: Machine.muted ? 0.5 : 1; value: Machine.volume; now: Machine.muted ? "Muted" : Machine.volume + "%"; onMoved: v => Machine.setVolume(v) } }
        SetRow { visible: Machine.speaker !== null; name: "Mute"; Flip { name: "Mute"; on: Machine.muted; onUsed: Machine.mute() } }
        SetRow { visible: Machine.ear !== null; name: "Microphone volume"; Range { name: "Microphone volume"; width: page.width < 440 ? 150 : 262; opacity: Machine.deaf ? 0.5 : 1; value: Machine.earVolume; now: Machine.deaf ? "Off" : Machine.earVolume + "%"; onMoved: v => Machine.setEar(v) } }
        SetRow { visible: Machine.ear === null; name: "Microphone"; help: "No microphone was found."; PageText { faint: true; text: "Not here" } }
    }
}
