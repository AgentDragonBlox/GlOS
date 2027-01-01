import GlOS
import QtQuick

// The solid signs of the Control Centre, in the manner of StatusMark and BatteryMark.
Item {
    id: mark
    property string kind // "net", "cable", "sound", "blue", "moon", "warm", "grid" or "leaf"
    property int level: 4 // of the Wi-Fi, or of the sound
    width: 20; height: 20
    StatusMark { visible: mark.kind === "net" || mark.kind === "cable"; cable: mark.kind === "cable"; level: mark.level }
    StatusMark { visible: mark.kind === "sound"; kind: "sound"; off: mark.level === 0; level: mark.level }
    Glyph { visible: mark.kind === "blue"; size: 20; thick: 2.9; path: Icons.blue }
    Glyph { visible: mark.kind === "moon"; size: 20; solid: true; path: "M20.300 14.600A9 9 0 1 1 9.400 3.700c.700-.200 1.200.500.900 1.100a7.300 7.300 0 0 0 8.900 8.900c.700-.200 1.300.300 1.100.900z" }
    Glyph { visible: mark.kind === "warm"; size: 20; solid: true; path: "M5.500 16a6.500 6.500 0 0 1 13 0z" }
    Glyph { visible: mark.kind === "warm"; size: 20; thick: 2.9; path: "M2.500 20h19M12 4v1.600M4 8.200l1.200 1.100M20 8.200l-1.200 1.100" }
    Grid { visible: mark.kind === "grid"; anchors.centerIn: parent; columns: 2; spacing: 2; Repeater { model: 4; Rectangle { width: 7; height: 7; radius: 2; color: "white" } } }
    Glyph { visible: mark.kind === "leaf"; size: 20; solid: true; path: "M20.500 3.500c.600 9-2.500 15.500-9.500 15.500-1.700 0-3.200-.500-4.300-1.400L4.400 20.700a1.200 1.200 0 0 1-1.800-1.600L5.300 16C4 11 7.500 5.500 20.500 3.500zM8 15.800C10 12.500 12.500 10.300 15.800 8.700 12 9.500 9.300 11.700 7.500 14.800z" }
}
