import GlOS
import QtQuick

// One line of what can be chosen: its name, and the choice at the right.
Item {
    id: line
    property string name
    default property alias what: spot.data
    width: parent?.width ?? 0; height: Math.max(34, spot.childrenRect.height + 6)
    PageText { anchors.verticalCenter: parent.verticalCenter; text: line.name }
    Item { id: spot; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: childrenRect.width; height: childrenRect.height }
}
