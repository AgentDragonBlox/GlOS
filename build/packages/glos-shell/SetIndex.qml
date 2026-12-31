pragma Singleton
import GlOS
import QtQuick
import Quickshell

// Every page and every setting with the words people may use for it, for the list and the search.
Singleton {
    readonly property var pages: [
        { name: "Internet", path: Icons.wifi, tile: "#1c86e0", help: "Wi-Fi, cable and VPN" },
        { name: "Devices", path: Icons.blue, tile: "#3d63d8", help: "Things connected to this computer" },
        { name: "Display", path: Icons.sun, tile: "#c96a10", gap: true, help: "What your screen shows, and how large" },
        { name: "Sound", path: Icons.vol, tile: "#d63c6c", help: "Where sound plays, and how loud" },
        { name: "Notifications", path: Icons.bell, tile: "#b8453a", help: "Who can interrupt you" },
        { name: "Battery", path: Icons.bat, tile: "#2b9248", help: "Charge and power" },
        { name: "Appearance", path: Icons.drop, tile: "#0f95b5", gap: true, help: "Glass, light and dark" },
        { name: "Desktop", path: Icons.grid, tile: "#7a4fd6", help: "Wallpaper, gadgets and windows" },
        { name: "Apps", path: Icons.bag, tile: "#a8720c", gap: true, help: "Everything installed" },
        { name: "Privacy", path: Icons.lock, tile: "#2f6f8f", help: "What apps can use" },
        { name: "Updates", path: Icons.sync, tile: "#16877a", help: "The newest version of GlOS" }
    ]
    readonly property var accounts: ({ name: "Accounts", path: Icons.user, tile: "#54708a", help: "Who can use this computer" })
    readonly property var rows: [
        ["Internet", "Wi-Fi", "wireless network internet online connection"], ["Internet", "Flight mode", "aeroplane airplane wireless off"], ["Internet", "Choose a network", "wifi wi-fi join connect password"], ["Internet", "VPN", "virtual private network work school wireguard"],
        ["Devices", "Bluetooth", "wireless pair"], ["Devices", "Add a device", "pair connect headphones earbuds mouse keyboard speaker"], ["Devices", "Pointer speed", "mouse cursor arrow sensitivity fast slow quick"], ["Devices", "Tap to click", "trackpad touchpad"], ["Devices", "Scroll like a phone", "natural direction reverse"], ["Devices", "Keyboard", "layout language typing keys letters qwerty azerty"], ["Devices", "Keyboard on the screen", "touch touchscreen virtual onscreen osk tablet fold type typing"],
        ["Display", "Text size", "bigger larger smaller tiny font read letters words"], ["Display", "Size of everything", "scale zoom bigger larger smaller tiny resolution screen"], ["Display", "Brightness", "dim bright dark screen light"], ["Display", "Night light", "blue warm yellow evening eyes tired bedtime"], ["Display", "Turn the picture", "rotate rotation orientation portrait landscape upright flip tablet fold lock sideways"], ["Display", "Smoothness", "refresh rate hertz hz"],
        ["Sound", "Speakers or headphones", "output play through headset earphones"], ["Sound", "Volume", "loud quiet mute silent sound"], ["Sound", "Microphone volume", "record voice input mic"],
        ["Notifications", "Do not disturb", "quiet silence focus messages popups interrupt pop"], ["Notifications", "Quiet in full screen", "games films presenting"],
        ["Battery", "Power", "performance speed mode saver fast save slow energy fan"], ["Battery", "Screen off", "display dark turn off away idle minutes"], ["Battery", "Sleep", "suspend standby away idle minutes"], ["Battery", "Lock when you come back", "password lock screen away"], ["Battery", "Save power when it runs low", "saver low empty"], ["Battery", "Lighter glass on battery", "transparency save last longer wallpaper"], ["Battery", "Stop charging at 80%", "limit health charge battery"],
        ["Appearance", "Light or dark", "dark mode night black theme bright white day sun sunset"], ["Appearance", "Glass style", "colour color clear blue black"], ["Appearance", "Glass strength", "transparency transparent blur see through frosted readable"], ["Appearance", "Where glass appears", "transparency solid pages windows white background everywhere edges"], ["Appearance", "Simpler glass when busy", "smooth slow lag stutter quality performance graphics"], ["Appearance", "Window buttons", "minimise maximise minimize maximize close corner traffic lights colour"], ["Appearance", "Bend what is behind the glass", "refraction"], ["Appearance", "Light follows the pointer", "glow shine"],
        ["Desktop", "Wallpaper", "background picture photo desktop image"], ["Desktop", "Gadgets", "widgets clock weather calendar music hide show"], ["Desktop", "Trash on the desktop", "recycle bin rubbish icon hide show"], ["Desktop", "Tile windows", "tiling automatic arrange side"], ["Desktop", "Taskbar", "dock hide bar bottom"], ["Desktop", "Small window pictures", "preview thumbnails"],
        ["Apps", "Open web pages with", "default browser internet links firefox chrome"], ["Apps", "Where apps go", "volume disk drive download install location store steam games space move"], ["Apps", "Uninstall an app", "remove delete installed programs software"], ["Apps", "Steam", "games play"],
        ["Privacy", "Microphone", "record voice listen mic spying"], ["Privacy", "Weather town", "location gps city"], ["Privacy", "Disk lock", "encryption encrypt stolen safe"],
        ["Updates", "Check for updates", "upgrade version new latest"], ["Updates", "Look every day", "automatic upgrade notification"], ["Updates", "Install security updates automatically", "critical important by itself auto"], ["Updates", "Go back to an earlier day", "restore undo rollback revert older version broken previous copy backup snapshot"],
        ["Accounts", "Password", "sign login passcode"], ["Accounts", "Fingerprint", "finger reader scanner touch unlock sign login biometric thumb"], ["Accounts", "Your name", "rename"], ["Accounts", "Your picture", "photo avatar face"], ["Accounts", "Add someone", "new user family guest account people person child kid"], ["Accounts", "Remove someone", "delete user account people person"]
    ]
    readonly property var skip: ["make", "the", "my", "a", "an", "to", "turn", "on", "change", "set", "how", "do", "does", "i", "is", "it", "its", "and", "for", "of", "with", "too", "very", "want", "can", "cant", "please", "me", "where", "who", "what", "are", "this", "that", "in", "at", "be", "get", "rid", "use", "so", "when", "why", "not", "no", "off", "dont", "keep", "keeps", "need", "more", "less", "much", "setting", "settings", "computer", "pc"]
    readonly property var every: [].concat(...[...pages, accounts].map(p => [{ name: p.name, where: p.help, whole: true, more: p.help }, ...rows.filter(r => r[0] === p.name).map(r => ({ name: r[1], where: p.name, whole: false, more: r[2] }))].map(x => Object.assign(x, { page: p.name, path: p.path, tile: p.tile, own: [...split(x.name), squeeze(x.name)], all: split(x.name + " " + x.more), run: squeeze(x.name + x.more) }))))

    function split(text: string): var { return text.toLowerCase().replace(/['\u2019]/g, "").split(/[^a-z0-9%]+/).filter(w => w) }
    function squeeze(text: string): string { return text.toLowerCase().replace(/[^a-z0-9]/g, "") }
    function stem(w: string): string { return w.length > 4 ? w.replace(/(ings?|ers?|ed|es|s|e)$/, "").replace(/(.)\1$/, "$1") : w.length > 3 ? w.replace(/s$/, "") : w }
    function near(a: string, b: string): bool { // one letter wrong, missing, extra or swapped
        if (a.length < 5 || Math.abs(a.length - b.length) > 1) return false;
        let i = 0, j = 0;
        while (i < a.length && a[i] === b[i]) i++;
        while (j < Math.min(a.length, b.length) - i && a[a.length - 1 - j] === b[b.length - 1 - j]) j++;
        return Math.max(a.length, b.length) - i - j <= 1 || (a.length === b.length && a.length - i - j === 2 && a[i] === b[i + 1] && a[i + 1] === b[i]);
    }
    function fit(w: string, x: var): int { // how well a word fits a setting: its name first, then the other words for it
        const root = stem(w), like = list => list.includes(w) ? 3 : list.some(y => stem(y) === root) ? 2.5 : list.some(y => y.startsWith(w)) ? 2 : 0;
        return 2 * like(x.own) || like(x.all) || (w.length > 3 && x.run.includes(w) ? 1 : 0) || (x.all.some(y => near(w, y)) ? 1 : 0);
    }
    function find(text: string): var { // settings that fit every word; if none does, the ones that fit the most
        const all = split(text), said = all.filter(w => !skip.includes(w));
        if (!said.length) return [];
        const hits = every.map((x, n) => { const f = said.map(w => fit(w, x)); return { x, n, count: f.filter(v => v).length, sum: f.reduce((a, b) => a + b, 0) + (x.whole ? (f.some(v => v >= 4) ? 3 : -1) : 0) + (f[0] ? 0.5 : 0) + (squeeze(x.name) === said.join("") ? 9 : 0) }; });
        const most = Math.max(...hits.map(h => h.count));
        return most ? hits.filter(h => h.count === most).sort((a, b) => b.sum - a.sum || a.n - b.n).slice(0, 7).map(h => h.x) : [];
    }
}
