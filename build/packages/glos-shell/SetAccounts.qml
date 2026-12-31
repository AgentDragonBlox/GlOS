import GlOS
import QtQuick
import Quickshell
import Quickshell.Io

SetPage {
    id: page
    title: "Accounts"
    help: "Who can use this computer."
    property string form: "" // "name", "password" or "add"
    property string note: ""
    property bool bad: false
    property string out: "" // who is about to be removed
    property var people: []
    property int least: 4
    Process { running: true; command: ["/usr/lib/glos/glos-lock", "on"]; onExited: code => { if (code === 0) page.least = 8 } } // it also opens the disk then
    function show(what: string): void { form = form === what ? "" : what; note = out = ""; }
    Process { id: who; running: true; command: ["sh", "-c", "getent passwd | awk -F: '$3>=1000 && $3<60000 {print $1\"\\t\"$5}'"]; stdout: StdioCollector { onStreamFinished: page.people = text.split("\n").filter(l => l).map(l => l.split("\t")).filter(l => l[0] !== Machine.login).map(l => ({ login: l[0], name: l[1].split(",")[0] || l[0] })) } }
    Process {
        id: admin
        property string word: ""
        property string done: ""
        stdinEnabled: true
        onStarted: if (word) { write(word + "\n"); word = ""; }
        stderr: StdioCollector { id: said }
        onExited: code => {
            if (code === 126 || code === 127) return;
            page.bad = code !== 0;
            page.note = code === 0 ? done : said.text.trim().split("\n").pop() || "That did not work.";
            if (code === 0) { page.form = page.out = ""; who.running = true; Machine.readName(); }
        }
        function ask(what: var, secret: string, then: string): void { command = ["pkexec", "--disable-internal-agent", "/usr/lib/glos/glos-admin", ...what]; word = secret; done = then; running = true; }
    }

    SetBanner {
        face: true
        head: Machine.person
        text: "Can change everything on this computer"
        PageButton { name: "Change picture"; onUsed: photos.open = true }
    }
    SetGroup {
        visible: page.note !== ""
        SetRow { name: page.bad ? "That did not work" : "Done"; bad: page.bad; help: page.note }
    }
    SetGroup {
        title: "You"
        SetRow { name: "Name"; help: Machine.person; PageButton { name: page.form === "name" ? "Cancel" : "Change"; onUsed: page.show("name") } }
        Row {
            visible: page.form === "name"
            spacing: 8; bottomPadding: 12
            Field { id: name; onPage: true; path: ""; width: 260; hint: "Your name"; onVisibleChanged: if (visible) { text = Machine.person; input.forceActiveFocus(); input.selectAll(); } onAccepted: saveName.used() }
            PageButton { id: saveName; blue: true; height: 30; name: "Save"; enabled: name.text.trim() !== ""; onUsed: if (enabled) admin.ask(["name", name.text.trim()], "", "Your name is changed.") }
        }
        SetRow { name: "Password"; PageButton { name: page.form === "password" ? "Cancel" : "Change"; onUsed: page.show("password") } }
        Column {
            visible: page.form === "password"
            spacing: 8; bottomPadding: 12
            onVisibleChanged: { one.text = ""; two.text = ""; if (visible) one.input.forceActiveFocus(); }
            Field { id: one; onPage: true; secret: true; path: Icons.lock; width: 320; hint: "New password"; onAccepted: two.input.forceActiveFocus() }
            Field { id: two; onPage: true; secret: true; path: Icons.lock; width: 320; hint: "The same one again"; onAccepted: savePassword.used() }
            Row {
                spacing: 10
                PageButton { id: savePassword; blue: true; height: 30; name: admin.running ? "Saving\u2026" : "Save"; enabled: !admin.running && one.text.length >= page.least && one.text === two.text; onUsed: if (enabled) admin.ask(["password"], one.text, "Your password is changed.") }
                PageText { height: 30; verticalAlignment: Text.AlignVCenter; faint: true; text: one.text && one.text.length < page.least ? "Use at least " + page.least + " letters or numbers." : two.text && one.text !== two.text ? "These are not the same yet." : "" }
            }
        }
    }
    // ---- Fingers. The desktop asks for the password before a new one counts.
    property string adding: "" // the finger that is being learnt
    property int touched: 0
    property string said: ""
    readonly property string next: Fingers.free[0] ?? ""
    Component.onCompleted: Fingers.look()
    Component.onDestruction: learns.running = false
    Process {
        id: learns
        command: ["stdbuf", "-oL", "fprintd-enroll", "-f", page.adding]
        stdout: SplitParser {
            onRead: line => {
                const now = /enroll-[a-z-]+/.exec(line)?.[0] ?? "";
                if (now === "enroll-stage-passed") { page.touched++; page.said = ""; }
                else if (now === "enroll-completed") { page.bad = false; page.note = Fingers.named(page.adding) + " opens your account now."; }
                else if (now === "enroll-duplicate") { page.bad = true; page.note = "The reader knows that finger already. Try another one."; }
                else if (now === "enroll-data-full") { page.bad = true; page.note = "The reader has no room for more fingers."; }
                else if (/^enroll-(failed|disconnected|unknown-error)$/.test(now)) { page.bad = true; page.note = "The reader could not learn that finger. Try again."; }
                else if (/retry|short|centered|remove|fast/.test(now)) page.said = now === "enroll-remove-and-retry" ? "Lift your finger, then touch it again." : "Not quite. Touch it again.";
            }
        }
        onExited: { page.adding = ""; Fingers.look(); }
    }
    Process { id: forgets; onExited: code => { page.bad = code !== 0; page.note = code !== 0 ? "That finger is still known. Try again." : "That finger is forgotten."; Fingers.look(); } }
    SetGroup {
        title: "Fingerprint"
        visible: Fingers.state === "ready" || Fingers.state === "unknown"
        SetRow { visible: Fingers.state === "unknown"; name: "This reader does not work yet"; help: "There is no Linux driver for it. If one comes, it arrives with the updates." }
        Repeater { model: Fingers.list; SetRow {
                id: finger
                required property string modelData
                name: Fingers.named(modelData)
                PageButton { name: "Remove"; enabled: !learns.running && !forgets.running; onUsed: { page.show(""); forgets.command = ["fprintd-delete", Quickshell.env("USER"), "-f", finger.modelData]; forgets.running = true; } }
            }
        }
        SetRow {
            visible: Fingers.state === "ready" && (page.next !== "" || page.adding !== "")
            name: page.adding ? Fingers.named(page.adding) : Fingers.list.length ? "Add another finger" : "Sign in with a finger"
            help: page.adding ? page.said || (page.touched ? "Good. Lift it and touch again, " + page.touched + (Fingers.touches ? " of " + Fingers.touches : "") + "." : "Touch the reader with this finger, again and again.") : "Your password always works too."
            Choice { visible: !page.adding && page.width >= 440; name: "Hand"; options: [{ value: "right", name: "Right" }, { value: "left", name: "Left" }]; value: page.hand; onPicked: v => page.hand = v }
            PageButton { name: page.adding ? "Stop" : "Add"; onUsed: { if (page.adding) { learns.running = false; return; } page.show(""); page.touched = 0; page.said = ""; page.adding = Fingers.free.find(f => f.startsWith(page.hand)) ?? page.next; learns.running = true; } }
        }
    }
    property string hand: "right"
    SetGroup {
        title: "Other people"
        Repeater { model: page.people; SetRow {
                id: person
                required property var modelData
                readonly property bool asked: page.out === modelData.login
                name: asked ? "Remove " + modelData.name + "?" : modelData.name
                help: asked ? "Their files will move to your home folder." : "Signs in as " + modelData.login
                picture: "icons/set-face.png"
                PageButton { visible: person.asked; name: "Keep"; onUsed: page.out = "" }
                PageButton { visible: !person.asked; name: page.form === "key:" + person.modelData.login ? "Cancel" : "New password"; onUsed: page.show("key:" + person.modelData.login) }
                PageButton {
                    blue: person.asked
                    name: "Remove"
                    onUsed: {
                        if (!person.asked) { page.show(""); page.out = person.modelData.login; return; }
                        admin.ask(["forget", person.modelData.login], "", person.modelData.name + " is removed. Their files are in your home folder.");
                    }
                }
            }
        }
        Row {
            visible: page.form.startsWith("key:")
            spacing: 8; bottomPadding: 12
            onVisibleChanged: { fresh.text = ""; if (visible) fresh.input.forceActiveFocus(); }
            readonly property var whose: page.people.find(p => "key:" + p.login === page.form) ?? null
            id: renew
            Field { id: fresh; onPage: true; secret: true; path: Icons.lock; width: 320; hint: "New password for " + (renew.whose?.name ?? ""); onAccepted: give.used() }
            PageButton { id: give; blue: true; height: 30; name: "Save"; enabled: !admin.running && fresh.text.length >= page.least; onUsed: if (enabled) admin.ask(["renew", renew.whose.login], fresh.text, renew.whose.name + " signs in with it from now on.") }
        }
        SetRow { name: "Add someone"; help: "They get their own files and look."; PageButton { name: page.form === "add" ? "Cancel" : "Add"; onUsed: page.show("add") } }
        Column {
            visible: page.form === "add"
            spacing: 8; bottomPadding: 12
            onVisibleChanged: { them.text = ""; key.text = ""; if (visible) them.input.forceActiveFocus(); }
            Field { id: them; onPage: true; path: Icons.user; width: 320; hint: "Their name"; onAccepted: key.input.forceActiveFocus() }
            Field { id: key; onPage: true; secret: true; path: Icons.lock; width: 320; hint: page.least > 4 ? "A password for them, at least " + page.least + " letters" : "A password for them"; onAccepted: add.used() }
            PageButton {
                id: add
                // Sign-in names have only plain small letters; accents are taken off.
                readonly property string login: them.text.trim().toLowerCase().normalize("NFD").replace(/[^a-z0-9]/g, "").replace(/^\d+/, "").slice(0, 30)
                blue: true; height: 30; name: "Add"; enabled: login !== "" && key.text.length >= page.least
                onUsed: if (enabled) admin.ask(["add", login, them.text.trim()], key.text, them.text.trim() + " can now sign in.")
            }
        }
    }
    SetPhotos {
        id: photos
        page: page
        title: "Your picture"
        value: Settings.all.face ?? ""
        first: [{ name: "Blue", label: "The usual one", value: "", show: Qt.resolvedUrl("icons/set-face.png").toString() },
            ...["Green", "Violet", "Coral", "Gold"].map(n => ({ name: n, label: n, value: "/usr/share/glos/shell/icons/face-" + n.toLowerCase() + ".png", show: Qt.resolvedUrl("icons/face-" + n.toLowerCase() + ".png").toString() }))]
        onPicked: value => Settings.set("face", value)
    }
}
