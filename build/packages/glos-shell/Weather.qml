pragma Singleton
import GlOS
import QtQuick
import Quickshell

// The weather in the town the person typed. Only that name, and the place it stands for,
// goes out, to open-meteo.com. Nothing is asked until a town is set, nor while
// the gadget is off, unless day and night follow the sun there.
Singleton {
    id: weather

    readonly property string wanted: Shelf.has("weather") || (Settings.all.followSun ?? false) ? Settings.all.town ?? "" : ""
    property string town: ""
    property bool known: false
    property int degrees: 0
    property string picture: ""
    property string words: wanted ? "Looking outside\u2026" : "Click to set your town"
    property var spot: null

    onWantedChanged: { known = false; picture = ""; spot = null; words = wanted ? "Looking outside\u2026" : "Click to set your town"; if (wanted) look(); }
    Component.onCompleted: if (wanted) look()
    Timer { interval: weather.known ? 1800000 : 60000; repeat: true; running: weather.wanted !== "" && weather.words !== "No town by that name"; onTriggered: weather.look() }

    function get(url: string, then: var): void {
        const ask = new XMLHttpRequest(), about = wanted;
        ask.onreadystatechange = () => {
            if (ask.readyState !== XMLHttpRequest.DONE || about !== weather.wanted) return;
            try { then(JSON.parse(ask.responseText)); }
            catch (e) { if (!weather.known) weather.words = "No answer. Is the internet connected?"; }
        };
        ask.open("GET", url);
        ask.send();
    }
    function look(): void {
        if (!spot) {
            get("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(wanted), found => {
                const p = found.results?.[0];
                if (!p) { weather.words = "No town by that name"; return; }
                weather.town = p.name;
                weather.spot = [p.latitude.toFixed(2), p.longitude.toFixed(2)];
                weather.look();
            });
            return;
        }
        const unit = Qt.locale().measurementSystem === Locale.ImperialUSSystem ? "&temperature_unit=fahrenheit" : "";
        get(`https://api.open-meteo.com/v1/forecast?latitude=${spot[0]}&longitude=${spot[1]}&current=temperature_2m,weather_code,is_day${unit}`, now => {
            const c = now.current.weather_code, day = now.current.is_day === 1;
            const [words, picture] = c === 0 ? [day ? "Sunny" : "Clear", day ? "sun" : "moon"] : c === 1 ? ["Mostly clear", day ? "partly" : "partly-night"] : c === 2 ? [day ? "Partly sunny" : "Some clouds", day ? "partly" : "partly-night"]
                : c === 3 ? ["Cloudy", "cloud"] : c < 50 ? ["Foggy", "fog"] : c < 58 ? ["Drizzle", "rain"] : c < 68 ? ["Rain", "rain"] : c < 78 ? ["Snow", "snow"] : c < 83 ? ["Showers", "rain"] : c < 90 ? ["Snow showers", "snow"] : ["Thunderstorm", "storm"];
            weather.degrees = Math.round(now.current.temperature_2m);
            weather.words = words;
            weather.picture = picture;
            weather.known = true;
        });
    }
}
