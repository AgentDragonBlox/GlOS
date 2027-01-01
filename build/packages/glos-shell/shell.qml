//@ pragma UseQApplication
import Quickshell
import Quickshell.Wayland

ShellRoot {
    // An update replaces these files while they are in use. What is running stays as it is until it starts again.
    settings.watchFiles: false
    Wallpaper {}
    Keeper { id: keeper }
    Roam {}
    Reminders {}
    Sticks { onPlugged: keeper.plugged() }
    // Keeps tiled and maximised windows clear of the bars.
    PanelWindow {
        screen: Desk.home
        visible: Desk.there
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
    TrayDrop {}
    TrayCard {}
    StartMenu {}
    ControlCentre {}
    Find {}
    Tip {}
    NoticeStack {}
    VolumePop {}
    KeysPop {}
    SpacePop {}
    Knocks {}
    Flash {}
    JumpList {}
    Clips {}
    DesktopMenu {}
    FolderMenu {}
    Picker {}
    OpenWindows {}
    AskAdmin {}
    NewWord {}
    KeysBoard {}
    Guide {}
    Shot {}
    FilmRim {}
    Lock {}
    Nap {}
}
