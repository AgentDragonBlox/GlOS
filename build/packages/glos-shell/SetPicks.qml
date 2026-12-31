import GlOS
import QtQuick
import Quickshell

// Apps to choose from: tick some, and they all come.
SetPage {
    id: page
    title: "Choose apps"
    help: "Tick what you want. There is more in the App store."
    property var wanted: []
    readonly property var getting: Shop.going
    function tick(id: string): void { wanted = wanted.includes(id) ? wanted.filter(w => w !== id) : [...wanted, id] }
    function called(id: string): string { for (const s of Shop.shelves) for (const a of s.apps) if (a.id === id) return a.name; return "An app"; }

    Repeater {
        model: Shop.shelves
        SetGroup {
            id: shelf
            required property var modelData
            title: modelData.name
            Flow {
                id: tiles
                readonly property int across: Math.max(2, Math.floor(width / 128))
                width: parent.width
                topPadding: 6; bottomPadding: 8
                Repeater {
                    model: shelf.modelData.apps
                    Press {
                        id: tile
                        required property var modelData
                        readonly property bool here: Shop.here(modelData.id)
                        readonly property bool waits: Shop.waits(modelData.id)
                        readonly property bool comes: waits && page.getting.now === modelData.id
                        readonly property bool wanted: page.wanted.includes(modelData.id)
                        width: Math.floor(tiles.width / tiles.across); height: 116
                        name: modelData.name
                        enabled: !waits
                        Accessible.checkable: true; Accessible.checked: wanted || here
                        onUsed: if (here) Quickshell.execDetached(["gtk-launch", modelData.id]); else page.tick(modelData.id)
                        Rectangle { anchors { fill: parent; margins: 2 } radius: 13; color: tile.wanted ? Tone.under : tile.lit || tile.activeFocus ? Qt.alpha(Tone.under, 0.6) : "transparent"; border { width: tile.wanted ? 1.5 : 0; color: "#1c80d2" } }
                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 12
                            width: 48; height: 48
                            Image {
                                id: face
                                anchors.fill: parent
                                source: Shop.seen >= 0 ? "file://" + Shop.pictures + tile.modelData.id + ".png" + (Shop.seen ? "?" + Shop.seen : "") : ""
                                sourceSize: Qt.size(96, 96); asynchronous: true; cache: false
                                opacity: tile.waits ? 0.35 : 1
                            }
                            Slab { visible: face.status !== Image.Ready; anchors { fill: parent; margins: 4 } radius: 11; high: Tone.well; Glyph { anchors.centerIn: parent; size: 20; path: Icons.bag; color: Tone.ink; opacity: 0.4 } }
                            Item { // the picture comes back from below, as much of it as is here
                                visible: tile.comes
                                anchors.bottom: parent.bottom
                                width: 48; height: 48 * page.getting.part
                                clip: true
                                Behavior on height { NumberAnimation { duration: 400 } }
                                Image { anchors.bottom: parent.bottom; width: 48; height: 48; source: face.source; sourceSize: Qt.size(96, 96); cache: false }
                            }
                        }
                        PageText { x: 4; y: 65; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; strong: true; text: tile.modelData.name }
                        PageText { x: 4; y: 84; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; lineHeight: 0.92; size: 11; faint: true; text: tile.comes ? Math.round(page.getting.part * 100) + "%" : tile.waits ? "Next" : tile.here ? "Installed" : page.getting.wrong[tile.modelData.id] ?? tile.modelData.does }
                        Rectangle { // the tick
                            visible: tile.wanted || tile.here
                            anchors { right: parent.right; rightMargin: (parent.width - 48) / 2 - 9; top: parent.top; topMargin: 7 }
                            width: 19; height: 19; radius: 10
                            color: tile.here ? "#2b9248" : "#1c80d2"
                            border { width: 1.5; color: "white" }
                            Glyph { anchors.centerIn: parent; size: 11; thick: 3.4; color: "white"; path: "M5 12.500l4.500 4.500L19 7.500" }
                        }
                    }
                }
            }
        }
    }
    Item { width: 1; height: 50 } // room for the button

    // Stays in sight at the bottom.
    PageButton {
        parent: page
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
        height: 38; blue: true
        visible: page.wanted.length > 0
        name: page.wanted.length === 1 ? "Get " + page.called(page.wanted[0]) : "Get " + page.wanted.length + " apps"
        onUsed: { Shop.get(page.wanted); page.wanted = []; }
    }
}
