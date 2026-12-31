import GlOS
import QtQuick

SetPage {
    id: page
    title: "Notifications"
    help: "Choose who can interrupt you."
    readonly property var muted: Settings.all.muted ?? []
    SetGroup {
        SetRow { name: "Do not disturb"; help: "Messages wait quietly until you turn this off."; Flip { name: "Do not disturb"; on: Settings.all.quiet ?? false; onUsed: Settings.set("quiet", !on) } }
        SetRow { name: "Quiet in full screen"; help: "While you play, present or watch a film."; Flip { name: "Quiet in full screen"; on: Settings.all.quietFull ?? true; onUsed: Settings.set("quietFull", !on) } }
    }
    SetGroup {
        title: "Apps"
        SetRow { visible: heard.count === 0; name: "Nobody yet"; help: "Apps appear here after they send their first message." }
        Repeater {
            id: heard
            model: Settings.all.heard ?? []
            SetRow {
                id: one
                required property var modelData
                app: Apps.of(modelData.id)
                name: app?.name || modelData.name
                Flip { name: one.name; on: !page.muted.includes(one.modelData.id); onUsed: Settings.set("muted", on ? [...page.muted, one.modelData.id] : page.muted.filter(m => m !== one.modelData.id)) }
            }
        }
    }
}
