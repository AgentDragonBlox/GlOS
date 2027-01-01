import QtMultimedia
import QtQuick

// The sound of a key. It is kept ready while the keyboard shows, as a click that comes late feels worse than none.
Item {
    id: click
    property int last: -1
    function play(key: var): void {
        const own = ["space", "delete", "enter"][[57, 14, 28].indexOf(key.key)];
        if (own) { (own === "space" ? space : own === "delete" ? rub : enter).play(); return; }
        last = (last + 1 + Math.floor(Math.random() * 4)) % 5; // never the same one twice. It does not tell which letter it was
        (letters.objectAt(last) as SoundEffect).play();
    }
    component Drop: SoundEffect { required property string key; source: "file:///usr/share/glos/sounds/key-" + key + ".wav" }
    Instantiator { id: letters; model: ["a", "b", "c", "d", "e"]; Drop { required property string modelData; key: modelData } }
    Drop { id: space; key: "space" }
    Drop { id: rub; key: "delete" }
    Drop { id: enter; key: "enter" }
}
