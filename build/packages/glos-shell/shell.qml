//@ pragma UseQApplication
import Quickshell
import Quickshell.Wayland

ShellRoot {
    // An update replaces these files while they are in use. What is running stays as it is until it starts again.
    settings.watchFiles: false
    Wallpaper {}
    Keeper {}
    Reminders {}
    Sticks {}
    // Keeps tiled and maximised windows clear of the bars.
    PanelWindow {
        anchors { left: true; right: true; bottom: true }
        implicitHeight: 1
        exclusiveZone: 78
        color: "transparent"
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "glos-room"
    }
    Gadgets {}
    AppsBar {}
    TrayBar {}
    StartMenu {}
    ControlCentre {}
    Find {}
    Tip {}
    NoticeStack {}
    VolumePop {}
    JumpList {}
    DesktopMenu {}
    FolderMenu {}
    Picker {}
    OpenWindows {}
    AskAdmin {}
    KeysBoard {}
    Lock {}
    Nap {}
}
