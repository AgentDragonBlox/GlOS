import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

// The language of apps, how dates and numbers are written, and what the keys type.
SetPage {
    id: page
    title: "Language"
    help: "What apps speak and what your keys type."

    readonly property string speaks: Settings.all.language || "en_GB"
    readonly property string counts: Settings.all.region || speaks
    property string now: "" // the language of this session
    property var all: [] // { value, name, note }
    property string wanted: "" // being fetched
    property string part: "" // "language" or "region"
    property string wrong: ""

    function called(code: string): string { // "de_DE" or "sr_RS@latin": Deutsch (Deutschland)
        const l = Qt.locale(code.replace(/@.*/, "")), at = code.split("@")[1];
        const name = l.nativeLanguageName || code;
        return name[0].toLocaleUpperCase() + name.slice(1) + (l.nativeTerritoryName ? " (" + l.nativeTerritoryName + ")" : "") + (at ? ", " + at : "");
    }
    Process {
        running: true
        command: ["sh", "-c", "sed -nE 's/^#? ?([a-z]{2,3}_[A-Z]{2})(\\.UTF-8)?(@[a-z]+)? UTF-8 *$/\\1\\3/p' /etc/locale.gen | sort -u; echo \"now ${LANG%%.*}\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                page.now = (lines.pop() ?? "").slice(4);
                // Those with a name of their own. The English one is for finding it.
                page.all = lines.filter(c => { const l = Qt.locale(c.replace(/@.*/, "")); return l.name.startsWith(c.split("_")[0]) && l.nativeLanguageName; })
                    .map(c => ({ value: c, name: page.called(c), note: "" })).sort((a, b) => a.name.localeCompare(b.name));
            }
        }
    }
    function choose(what: string, code: string): void {
        if (work.running || code === (what === "language" ? speaks : counts)) return;
        part = what; wanted = code; wrong = "";
        work.command = ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", "language", code, what];
        work.running = true;
    }
    Process {
        id: work
        stderr: StdioCollector { id: said }
        onExited: code => {
            if (code === 0 || code === 3) Settings.set(page.part, page.wanted);
            page.wrong = code === 3 ? "Firefox stays in English until its words can be downloaded. Choose the language again when you are online." : code === 0 || code === 126 || code === 127 ? "" : said.text.trim().split("\n").pop() || "That did not work.";
            page.wanted = "";
        }
    }
    readonly property bool later: now !== "" && speaks !== now && wanted === "" || Settings.all.region !== undefined && counts !== (Quickshell.env("LC_TIME") || Quickshell.env("LANG") || "").replace(/\.UTF-8/, "") && wanted === ""
    SetBanner {
        visible: page.later
        picture: "icons/set-globe.png"
        head: "Sign out to use it"
        text: "Apps speak the new language after you sign in again."
        PageButton { blue: true; name: "Sign out"; onUsed: Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.exit()"]) }
    }
    SetGroup {
        SetRow { name: "Language"; help: page.called(page.wanted && page.part === "language" ? page.wanted : page.speaks); PageButton { name: page.wanted && page.part === "language" ? "Fetching\u2026" : "Change"; enabled: !page.wanted; onUsed: tongues.open = true } }
        SetRow {
            name: "Dates and numbers"
            readonly property var l: Qt.locale(page.counts.replace(/@.*/, ""))
            help: page.called(page.counts) + ": " + new Date(2027, 0, 31).toLocaleDateString(l, Locale.ShortFormat) + ", " + Number(1234.5).toLocaleString(l, "f", 2) + " " + l.currencySymbol()
            PageButton { name: page.wanted && page.part === "region" ? "Fetching\u2026" : "Change"; enabled: !page.wanted; onUsed: lands.open = true }
        }
    }
    PageText { visible: page.wrong !== ""; x: 14; width: parent.width - 28; color: Tone.wrong; text: page.wrong }
    SetGroup {
        title: "Keyboards"
        SetRow { name: "Keyboard"; help: Boards.called(Boards.main); PageButton { name: "Change"; onUsed: first.open = true } }
        SetRow {
            name: "Second keyboard"
            help: Boards.second ? Boards.called(Boards.second) + ". Windows + Space changes between them." : "To type in another language."
            PageButton { visible: Boards.second !== ""; name: "Remove"; onUsed: { Settings.set("keyboardNow", ""); Settings.set("keyboard2", ""); } }
            PageButton { name: Boards.second ? "Change" : "Add"; onUsed: other.open = true }
        }
    }
    SetChooser { id: tongues; page: page; title: "Language"; none: "No language by that name."; rows: page.all; value: page.speaks; onPicked: value => page.choose("language", value) }
    SetChooser { id: lands; page: page; title: "Dates and numbers"; none: "Nothing by that name."; rows: page.all; value: page.counts; onPicked: value => page.choose("region", value) }
    SetChooser { id: first; page: page; title: "Keyboard"; none: "No keyboard by that name."; rows: Boards.all; value: Boards.main; onPicked: value => { if (value === Boards.second) Settings.set("keyboard2", ""); Settings.set("keyboardNow", ""); Settings.set("keyboard", value); } }
    SetChooser { id: other; page: page; title: "Second keyboard"; none: "No keyboard by that name."; rows: Boards.all.filter(b => b.value !== Boards.main); value: Boards.second; onPicked: value => Settings.set("keyboard2", value) }
}
