pragma Singleton
import QtQuick

// Scrolling over something that goes in steps: a level, or pages. A wheel sends one message for each notch, but a touchpad
// sends dozens in one swipe, so what it says is added up until it makes a step. There is one pointer, so one sum will do.
QtObject {
    id: roll
    property real sum: 0
    property double last: 0
    function swipes(wheel: var): bool { return wheel.phase !== Qt.NoScrollPhase } // a wheel tells of pixels too, but it has no beginning and no end
    function steps(wheel: var, far: real): int { // 'far': how long a touchpad has to be stroked for one step
        const way = swipes(wheel) ? (wheel.pixelDelta.y || wheel.pixelDelta.x) / far : (wheel.angleDelta.y || wheel.angleDelta.x) / 120, now = Date.now();
        if (now - last > 400 || way * sum < 0) sum = 0;
        last = now; sum += way;
        const whole = Math.trunc(sum + Math.sign(sum) * 0.001);
        sum -= whole;
        return whole;
    }
    // Up is always louder and more, also where natural scrolling turns pages the other way. Hyprland does not say that it turned
    // them ('inverted' stays false), so the setting does.
    function level(wheel: var): int { return (swipes(wheel) ? Settings.all.padScroll ?? true : Settings.all.naturalScroll ?? false) ? -steps(wheel, 30) : steps(wheel, 30) }
    function pages(wheel: var): int { return -steps(wheel, 100) } // 1 is the next one
}
