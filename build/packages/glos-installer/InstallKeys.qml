import QtQuick
import GlOS

InstallPage {
    id: page
    title: "Keyboard and time zone"
    sub: Plan.zone ? "It is " + (Plan.zones.find(z => z.value === Plan.zone)?.note.split(", ").pop() ?? "") + " in " + Plan.town + "." : "Click your country on the globe, or type a city."
    InstallList {
        id: boards
        width: (parent.width - 20) / 2
        room: parent.height - y - 109
        title: "Keyboard"; hint: "Find a language"
        rows: Plan.boards; value: Plan.keyboard
        onPicked: value => Settings.set("keyboard", value)
    }
    Field { y: parent.height - 32; width: boards.width; height: 32; onPage: true; clear: true; path: ""; hint: "Type here to try it" }
    start: Plan.zone ? null : cities.field
    InstallList {
        id: cities
        x: boards.width + 20
        width: boards.width
        room: parent.height - 69
        title: "Time zone"; hint: "Find a city or country"
        rows: Plan.zones; value: Plan.zone
        onPicked: value => { Plan.zone = value; clear(); page.Window.window.settle(); }
        instead: Globe { zones: Plan.zones; value: Plan.zone; onPicked: value => cities.picked(value) }
    }
}
