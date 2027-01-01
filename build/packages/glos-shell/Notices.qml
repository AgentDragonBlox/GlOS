pragma Singleton
import GlOS
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// Messages from programs and from GlOS itself.
// 'showing' are on screen now, 'kept' are the ones waiting in the Control Centre.
Singleton {
    id: notices

    property var showing: []
    property var kept: []
    property int count: 0
    signal came // one was put on the screen
    property var on: Desk.home // the screen they come to: the one in use when the first came
    readonly property bool quiet: (Settings.all.quiet ?? false) || (Desk.showing && (Settings.all.quietFull ?? true))
    // Apps the person does not want to hear from, and every app that ever sent something.
    readonly property var muted: Settings.all.muted ?? []
    readonly property var heard: Settings.all.heard ?? []

    function tell(title: string, text: string, icon: string, glyph: string): void {
        add({ title: title, text: text, icon: icon, glyph: glyph ?? "", actions: [], urgent: false, stay: 6000 });
    }
    function add(notice: var): void {
        notice.key = ++count;
        notice.at = new Date();
        if (!quiet || notice.urgent || notice.own) // what the person just did themself is always shown
        {
            if (!showing.length) on = Desk.near();
            showing = [...showing, notice].slice(-3);
            came();
        }
        if (!quiet && !notice.own && notice.sound !== "") Sounds.ring(notice.sound ?? (notice.urgent ? "important" : "message"));
        if (!notice.passing)
            kept = [notice, ...kept].slice(0, 20);
    }
    // How tall the picture in a message is, 308 wide at most.
    function pictureTall(wide: real): real { return Math.round(Math.max(64, Math.min(172, 308 / wide))) }
    // Takes the ones like this off the screen. True when there were any.
    function quit(like: var): bool { const some = showing.some(like); if (some) showing = showing.filter(n => !like(n)); return some }
    // Off the screen, but still in the Control Centre.
    function hide(notice: var): void { showing = showing.filter(n => n.key !== notice.key) }
    function drop(notice: var): void {
        // Pressing one of its buttons may already have ended it.
        const there = kept.concat(showing).some(n => n.key === notice.key);
        hide(notice);
        kept = kept.filter(n => n.key !== notice.key);
        if (there) notice.from?.dismiss();
    }
    function clear(): void { for (const n of kept.slice()) drop(n) }
    function use(notice: var): void {
        const main = notice.from?.actions.find(a => a.identifier === "default");
        const window = notice.from ? Windows.all.find(w => [notice.from.desktopEntry, notice.from.appName].some(x => x && x.toLowerCase() === w.appId.toLowerCase())) : null;
        if (main) Desk.opening(notice.appId ?? "");
        main?.invoke();
        notice.go?.();
        if (window) Windows.show(window);
        drop(notice);
    }

    NotificationServer {
        bodySupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: from => {
            const id = from.desktopEntry || from.appName;
            if (id && !notices.heard.some(h => h.id === id)) Settings.set("heard", [...notices.heard, { id: id, name: from.appName || id }].slice(-40));
            if (notices.muted.includes(id)) return;
            from.tracked = true;
            // A program may replace its own message, for example while something downloads.
            const olds = notices.kept.concat(notices.showing).filter(n => n.id === from.id);
            for (const old of olds) {
                notices.hide(old);
                notices.kept = notices.kept.filter(n => n.key !== old.key);
            }
            const notice = {
                id: from.id, from: from, title: from.summary || from.appName, glyph: "",
                // Plain words only: a message cannot bring its own markup.
                text: from.body.replace(/<br\s*\/?>/gi, " ").replace(/<[^>]*>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/\s+/g, " ").trim(),
                picture: from.image, name: from.appName, appId: from.desktopEntry || from.appName,
                actions: from.actions.filter(a => a.identifier !== "default").slice(0, 2),
                urgent: from.urgency === NotificationUrgency.Critical, passing: from.transient,
                sound: olds.length || from.hints["suppress-sound"] ? "" : undefined, // it rang before, or has a sound of its own
                stay: from.expireTimeout > 0 ? Math.max(3000, Math.min(30000, from.expireTimeout)) : 7000 // thousandths of a second
            };
            from.closed.connect(() => {
                notices.hide(notice);
                notices.kept = notices.kept.filter(n => n.key !== notice.key);
            });
            notices.add(notice);
        }
    }
}
