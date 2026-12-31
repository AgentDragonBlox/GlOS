import GlOS
import Qt.labs.folderlistmodel
import QtQuick
import Quickshell
import Quickshell.Io

// What lies in the Desktop folder, down the left side. A double click opens it.
Item {
    id: icons
    property string chosen: ""
    readonly property string place: Quickshell.env("HOME") + "/Desktop/"
    function ask(icon: Item, x: real, y: real, what: var): void { const p = icon.mapToItem(icons, x, y); Desk.askAt(p.x, p.y, "", what) }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => { icons.chosen = ""; if (mouse.button === Qt.RightButton) Desk.askAt(mouse.x, mouse.y, "", null) }
        pressAndHoldInterval: 500
        property bool finger: false // asked at the press: Qt says of every long press that it was one
        onPressed: mouse => finger = mouse.source === Qt.MouseEventSynthesizedByQt
        onPressAndHold: mouse => { if (finger) Desk.askAt(mouse.x, mouse.y, "", null); else mouse.accepted = false } // a finger has no right button
    }
    FolderListModel {
        id: folder
        folder: "file://" + Quickshell.env("HOME") + "/Desktop"
        showDirsFirst: true
    }
    // What was thrown away. The folder has to be there to be watched.
    FolderListModel { id: trash; showHidden: true; showOnlyReadable: false }
    Process {
        running: true
        command: ["mkdir", "-p", "-m", "700", Quickshell.env("HOME") + "/.local/share/Trash/files"]
        onExited: trash.folder = "file://" + Quickshell.env("HOME") + "/.local/share/Trash/files"
    }
    Flow {
        x: 24; y: 30
        height: parent.height - 150
        flow: Flow.TopToBottom
        spacing: 20
        DesktopIcon {
            id: bin
            visible: Settings.all.deskTrash ?? true
            readonly property bool full: trash.folder.toString().endsWith("/Trash/files") && trash.count > 0
            name: "Trash"
            picture: full ? "icons/pic-bin-full.png" : "icons/pic-bin.png"
            chosen: icons.chosen === "trash:"
            onUsed: icons.chosen = "trash:"
            onOpened: Apps.openPath("trash:", true)
            onAsked: (x, y) => icons.ask(bin, x, y, { trash: true, full: full })
        }
        Repeater {
            model: folder
            DesktopIcon {
                id: icon
                required property string fileName
                required property bool fileIsDir
                // A shortcut shows the name and picture of what it opens.
                readonly property bool link: !fileIsDir && fileName.endsWith(".desktop")
                readonly property string entry: (/\[Desktop Entry\]([^]*?)(\n\[|$)/.exec(sheet.words) ?? ["", ""])[1]
                readonly property string sign: /^Icon=(.+)$/m.exec(entry)?.[1].trim() ?? ""
                name: /^Name=(.+)$/m.exec(entry)?.[1].trim() ?? fileName.replace(/\.desktop$/, "")
                picture: !link ? "icons/" + Finder.kindOf(fileName, fileIsDir)[1] + ".png" : sign.startsWith("/") ? Settings.file(sign) : Apps.picture({ theme: sign })
                chosen: icons.chosen === fileName
                FileView { id: sheet; property string words: loaded ? text() : ""; path: icon.link ? icons.place + icon.fileName : ""; printErrors: false; watchChanges: true; onFileChanged: reload() }
                onUsed: icons.chosen = fileName
                onOpened: Apps.openPath(icons.place + fileName, fileIsDir)
                // Apps name their shortcut after themselves, which tells what there is to uninstall.
                onAsked: (x, y) => icons.ask(icon, x, y, { name: name, path: icons.place + fileName, folder: fileIsDir, link: link, app: link && DesktopEntries.applications.values.some(e => e.id === fileName.slice(0, -8)) ? fileName.slice(0, -8) : "" })
            }
        }
    }
}
