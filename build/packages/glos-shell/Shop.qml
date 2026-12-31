pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Apps that most people want, to choose from. They come from Flathub, like everything in the App store.
Singleton {
    id: shop
    readonly property var shelves: [
        { name: "Office", apps: [["LibreOffice", "org.libreoffice.LibreOffice", "Documents, tables, slides"], ["ONLYOFFICE", "org.onlyoffice.desktopeditors", "Closest to Microsoft Office"], ["Thunderbird", "org.mozilla.thunderbird", "Mail"], ["Obsidian", "md.obsidian.Obsidian", "Notes"]] },
        { name: "Talk", apps: [["Discord", "com.discordapp.Discord", "Groups and voice"], ["Telegram", "org.telegram.desktop", "Messages"], ["Signal", "org.signal.Signal", "Private messages"], ["ZapZap", "com.rtosta.zapzap", "For WhatsApp"], ["Zoom", "us.zoom.Zoom", "Video calls"]] },
        { name: "Watch and listen", apps: [["VLC", "org.videolan.VLC", "Plays any film"], ["Spotify", "com.spotify.Client", "Music"], ["calibre", "com.calibre_ebook.calibre", "Books"]] },
        { name: "Make", apps: [["GIMP", "org.gimp.GIMP", "Edit photos"], ["Krita", "org.kde.krita", "Paint"], ["Inkscape", "org.inkscape.Inkscape", "Draw"], ["Audacity", "org.audacityteam.Audacity", "Edit sound"], ["OBS Studio", "com.obsproject.Studio", "Stream and record"], ["Blender", "org.blender.Blender", "3D"], ["VS Code", "com.visualstudio.code", "Write programs"]] },
        { name: "Play", apps: [["Heroic", "com.heroicgameslauncher.hgl", "Epic and GOG games"], ["Prism Launcher", "org.prismlauncher.PrismLauncher", "Minecraft"], ["RetroArch", "org.libretro.RetroArch", "Old games"]] },
        { name: "Useful", apps: [["Google Chrome", "com.google.Chrome", "Another web browser"], ["Bitwarden", "com.bitwarden.desktop", "Keeps passwords"], ["LocalSend", "org.localsend.localsend_app", "Send files nearby"], ["qBittorrent", "org.qbittorrent.qBittorrent", "Torrents"]] }
    ].map(s => ({ name: s.name, apps: s.apps.map(([name, id, does]) => ({ name: name, id: id, does: does })) }))
    readonly property string pictures: "/var/lib/flatpak/appstream/flathub/x86_64/active/icons/128x128/"
    property int seen: 0 // goes up when the pictures are there
    property var going: ({ done: true, all: [], here: [], wrong: {}, now: "", part: 0 })
    function here(id: string): bool { return DesktopEntries.applications.values.some(e => e.id === id) || !going.done && going.here.includes(id) }
    function waits(id: string): bool { return !going.done && going.all.includes(id) && !going.here.includes(id) && !going.wrong[id] }
    function get(ids: var): void { if (ids.length) Quickshell.execDetached(["/usr/lib/glos/glos-get", "get", ...ids]) }
    Process { running: true; command: ["/usr/lib/glos/glos-get", "list"]; onExited: shop.seen++ }
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp") + "/glos-get.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { shop.going = JSON.parse(text()); } catch (e) {} }
    }
}
