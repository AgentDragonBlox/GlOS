import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// Says when a USB stick or another disk was plugged in, and offers to open it in Files.
Scope {
    id: sticks
    property var here: null // what is plugged in, by device; nothing yet at the start
    property var notes: ({})
    signal plugged

    function take(list: var): void {
        const now = {};
        const walk = (parts, loose, maker) => {
            for (const d of parts) {
                const away = loose || d.rm || d.hotplug, name = (d.model ?? "").trim() || maker;
                if (away && d.fstype && d.fstype !== "swap") now[d.path] = { name: d.label || name || "USB stick", open: (d.mountpoints ?? []).some(m => m), at: (d.mountpoints ?? []).find(m => m && m !== "[SWAP]") ?? "" };
                if (d.fstype !== "BitLocker" && d.fstype !== "crypto_LUKS") walk(d.children ?? [], away, name); // what is in a locked one belongs to it
            }
        };
        walk(list, false, "");
        if (here !== null && Object.keys(now).some(p => !here[p])) { Sounds.play("plug-in"); sticks.plugged(); }
        else if (here !== null && Object.keys(here).some(p => !now[p])) Sounds.play("plug-out");
        for (const path in now) if (now[path].open && here !== null && !here[path]?.open && now[path].at) Virus.start("stick", [now[path].at], now[path].name);
        for (const path in now) {
            if (here === null || here[path] || now[path].open) continue;
            const open = () => Quickshell.execDetached(["glos-files", "--stick", path]);
            const note = { title: now[path].name, text: "Plugged in", icon: "files", glyph: "", actions: [{ text: "Open", invoke: open }], urgent: false, sound: "", stay: 10000, go: open };
            Notices.add(note);
            notes[path] = note;
        }
        for (const path in notes) if (!now[path]) { Notices.drop(notes[path]); delete notes[path]; }
        here = now;
    }
    Process {
        id: ask
        command: ["lsblk", "-J", "-o", "NAME,PATH,LABEL,FSTYPE,MOUNTPOINTS,RM,HOTPLUG,MODEL"]
        stdout: StdioCollector { onStreamFinished: { try { sticks.take(JSON.parse(text).blockdevices); } catch (e) {} } }
    }
    Process {
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=block"]
        running: true
        stdout: SplitParser { onRead: line => { if (/ (add|change|remove) /.test(line)) soon.restart() } }
    }
    Timer { id: soon; interval: 700; onTriggered: ask.running = true }
    Component.onCompleted: { ask.running = true; Virus.watch(); }
}
