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
                name: Machine.plain(modelData)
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
    SetGroup {
        title: "Sounds of GlOS"
        SetRow { name: "Play sounds"; Flip { name: "Play sounds"; on: Sounds.on; onUsed: Settings.set("sounds", !on) } }
        Repeater {
            model: [["sign-in", "Signing in"], ["leave", "Signing out and turning off"], ["message", "Messages"], ["important", "Important messages"], ["remind", "Calendar reminders"], ["battery", "Low battery"],
                ["plug", "Charger and USB sticks", "plug-in"], ["volume", "Volume and brightness"], ["key", "Keyboard on the screen", "key-a"], ["ask", "Asking for your password"], ["no", "Wrong password and Terminal bell"], ["trash", "Emptying the trash"]]
            SetRow {
                id: one
                required property var modelData
                name: modelData[1]
                opacity: Sounds.on ? 1 : 0.45 // they stay, or the page would jump away from under the pointer
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Hear { anchors.verticalCenter: parent.verticalCenter; name: "Hear " + one.name; sound: one.modelData[2] ?? one.modelData[0] }
                Item { width: 4; height: 1 }
                Flip { anchors.verticalCenter: parent.verticalCenter; name: one.name; enabled: Sounds.on; opacity: 1; on: !Sounds.off.includes(one.modelData[0]); onUsed: Settings.set("soundsOff", on ? [...Sounds.off, one.modelData[0]] : Sounds.off.filter(n => n !== one.modelData[0])) }
            }
        }
    }
}
