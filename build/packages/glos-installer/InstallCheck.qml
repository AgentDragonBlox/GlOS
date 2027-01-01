import QtQuick
import GlOS

InstallPage {
    id: page
    title: Plan.stick === "damaged" ? "The USB stick has a fault" : "Ready to install"
    sub: Plan.stick === "damaged" ? "Nothing was changed. Write GlOS to the stick again, or use another stick." : Plan.loss
    Component.onCompleted: Plan.look() // a disk may have come or gone
    Column {
        width: parent.width
        visible: Plan.stick !== "damaged"
        Repeater {
            model: [
                { name: Plan.way === "hand" ? "Divided by hand" : Plan.way === "again" ? "In place of the old GlOS" : Plan.way === "free" ? (Plan.windows ? "Next to Windows" : "The free space") : "The whole disk", now: Plan.way === "hand" ? "GlOS gets " + Plan.gb(Plan.hand.bytes) + "." : Plan.disk && Plan.way === "again" ? "Only that is erased. The rest is not touched." : Plan.disk && Plan.way === "free" ? "GlOS gets " + Plan.gb(Plan.disk.free) + ". The rest is not touched." : Plan.disk && Plan.way ? (Plan.disk.name || Plan.disk.disk) + ", " + Plan.gb(Plan.disk.size) + (Plan.disk.holds === "nothing" ? ". It is empty." : ". What is on it now is erased.") : "Choose where GlOS goes", to: 2 },
                { name: "Keyboard and time zone", now: (Plan.boards.find(b => b.value === Plan.keyboard)?.name ?? Plan.keyboard) + ", " + (Plan.zone ? Plan.town + " time" : "no city yet"), to: 1 },
                { name: Plan.person.trim() || "Your name", now: "Computer name: " + Plan.host, to: 3 },
                ...(Plan.lock ? [{ name: "Disk lock", now: "On. The computer asks for your password when it starts.", to: 3 }] : []),
                { name: "Look", now: Look.glass.charAt(0).toUpperCase() + Look.glass.slice(1) + " glass, " + (Settings.all.followSun ? "follows the sun" : Look.night ? "dark" : "light"), to: 4 },
                { name: "Internet", now: Machine.online ? "Connected" + (Machine.network ? " to " + Machine.network.name : "") : "Not connected. You can connect later.", to: 0 }
            ]
            Item {
                id: fact
                required property var modelData
                required property int index
                width: parent.width; height: 61
                Rectangle { visible: fact.index > 0; width: parent.width; height: 1; color: Tone.line }
                PageText { y: 10; width: parent.width - 110; wrapMode: Text.NoWrap; elide: Text.ElideRight; size: 15; strong: true; text: fact.modelData.name }
                PageText { y: 31; width: parent.width - 110; wrapMode: Text.NoWrap; elide: Text.ElideRight; size: 14; text: fact.modelData.now }
                PageButton { clear: true; anchors { right: parent.right; verticalCenter: parent.verticalCenter } height: 30; name: "Change"; onUsed: Plan.step = fact.modelData.to }
            }
        }
    }
}
