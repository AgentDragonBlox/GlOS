import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// The person's own pictures, newest first.
SetChooser {
    id: photos
    property var first: []
    property var files: []
    photos: true
    none: "There are no pictures in your Pictures folder yet."
    rows: [...first, ...files]
    onOpenChanged: if (open) look.running = true
    property Process look: Process {
        command: ["sh", "-c", 'find "$HOME/Pictures" "$HOME/Downloads" -maxdepth 4 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \\) -size +8k -printf "%T@\\t%p\\n" 2>/dev/null | sort -rn | head -n 120 | cut -f2-']
        stdout: StdioCollector { onStreamFinished: photos.files = text.split("\n").filter(l => l).map(p => ({ name: p.split("/").pop(), value: p, show: Settings.file(p) })) }
    }
}
