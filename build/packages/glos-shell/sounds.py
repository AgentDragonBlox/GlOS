#!/usr/bin/env python3
"""The sounds of GlOS, made from nothing: glass and water. Python and numpy write the sound-*.wav files next to this one:
python sounds.py. The package only takes the files, so building GlOS does not need this."""
import os
import wave

import numpy as np

RATE = 48000
HERE = os.path.dirname(os.path.abspath(__file__))
NOTE = {n: 440 * 2 ** ((i - 9) / 12) for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}
rng = np.random.default_rng(7)


def hz(name):
    return NOTE[name[:-1]] * 2 ** (int(name[-1]) - 4)


def room(seconds):
    return np.zeros((int(seconds * RATE), 2))


def put(into, sound, at, loud=1.0, side=0.0):
    """side: -1 left, 1 right"""
    start = int(at * RATE)
    sound = sound[: max(0, len(into) - start)]
    turn = (side + 1) * np.pi / 4
    into[start : start + len(sound), 0] += sound * loud * np.cos(turn) * 1.414
    into[start : start + len(sound), 1] += sound * loud * np.sin(turn) * 1.414


def rise(t, seconds):
    return np.sin(np.clip(t / seconds, 0, 1) * np.pi / 2) ** 2


def struck(f, long=1.6, bright=0.5):
    """A small glass bowl, tapped with something soft. Its higher tones are not in tune with it and die first: that is what makes it glass."""
    t = np.arange(int(long * 2.6 * RATE)) / RATE
    out = np.zeros_like(t)
    for ratio, loud, life in ((1, 1, 1), (2.0, 0.22, 0.6), (2.76, 0.30 * bright, 0.34), (5.40, 0.16 * bright, 0.15), (8.93, 0.07 * bright, 0.07)):
        if f * ratio < 15000:
            # Two almost equal tones each, as in real glass, which is never quite round
            for off in (-0.35, 0.35):
                out += 0.5 * loud * np.sin(2 * np.pi * (f * ratio + off * ratio) * t + (0.4 if off > 0 else 0)) * np.exp(-t / (long * 0.42 * life))
    return out * rise(t, 0.004)


def rubbed(f, seconds, swell=0.9, fall=1.2):
    """A wet finger on the rim of a glass: it swells, and trembles a little."""
    t = np.arange(int(seconds * RATE)) / RATE
    tremble = 1 + 0.06 * np.sin(2 * np.pi * 4.6 * t + rng.random() * 6) * rise(t, 1.2)
    out = sum(loud * np.sin(2 * np.pi * f * r * t + rng.random() * 6) for r, loud in ((1, 1), (1.003, 0.55), (0.9975, 0.45), (2, 0.16), (3.01, 0.05)))
    return out * tremble * rise(t, swell) * rise(seconds - t, fall)


def drop(f, life=0.075):
    """A drop in still water: a round tone that climbs as the bubble closes."""
    t = np.arange(int(0.5 * RATE)) / RATE
    tone = f * (1 + 0.9 * (1 - np.exp(-t / 0.05)))
    return np.sin(2 * np.pi * np.cumsum(tone) / RATE) * np.exp(-t / life) * rise(t, 0.003)


def smooth(x, cut):
    """Takes away what is above cut"""
    spectrum, f = np.fft.rfft(x, axis=0), np.fft.rfftfreq(len(x), 1 / RATE)
    shape = 1 / np.sqrt(1 + (f / cut) ** 4)
    return np.fft.irfft(spectrum * (shape[:, None] if x.ndim > 1 else shape), len(x), axis=0)


def hall(x, seconds=1.8, amount=0.25):
    """The space around it"""
    n = int(seconds * 1.6 * RATE)
    t = np.arange(n) / RATE
    echo = rng.standard_normal((n, 2)) * np.exp(-t / (seconds * 0.24))[:, None] * rise(t, 0.025)[:, None]
    echo = smooth(echo, 4200)
    echo /= np.sqrt((echo**2).sum(axis=0))
    size = 1 << int(np.ceil(np.log2(len(x) + n)))
    wet = np.fft.irfft(np.fft.rfft(x, size, axis=0) * np.fft.rfft(echo, size, axis=0), size, axis=0)[: len(x)]
    return x + wet * amount


def end(x, seconds=0.5):
    t = np.arange(len(x)) / RATE
    x = x - x.mean(axis=0)
    return x * rise(len(x) / RATE - t, seconds)[:, None] * rise(t, 0.002)[:, None]


def weigh(x):
    """How loud it feels, in LUFS: the loudest 0.4 seconds, weighted like the ear does (BS.1770)"""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    s = 1j * f
    shelf = 10 ** (4 / 20 / (1 + (1500 / np.maximum(f, 1)) ** 4))
    heard = np.fft.irfft(np.fft.rfft(x, axis=0) * (shelf / np.sqrt(1 + (38 / np.maximum(f, 0.1)) ** 4))[:, None], len(x), axis=0)
    power = np.cumsum((heard**2).sum(axis=1))
    n = int(0.4 * RATE)
    return -0.691 + 10 * np.log10(((power[n:] - power[:-n]) / n).max())


def noise(seconds):
    return rng.standard_normal(int(seconds * RATE))


def band(x, low, high):
    return smooth(x, high) - smooth(x, low)


def blub(f, life=0.09, fall=0.45):
    """A bubble that sinks: a round tone that falls"""
    t = np.arange(int(0.6 * RATE)) / RATE
    tone = f * (1 - fall * (1 - np.exp(-t / 0.06)))
    return np.sin(2 * np.pi * np.cumsum(tone) / RATE) * np.exp(-t / life) * rise(t, 0.004)


def knock(f, life=0.05):
    """Glass held in the hand and tapped: it cannot ring"""
    t = np.arange(int(0.5 * RATE)) / RATE
    out = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / (life * l)) for r, a, l in ((1, 1, 1), (2.0, 0.35, 0.7), (2.76, 0.4, 0.45), (5.4, 0.18, 0.2)))
    return out * rise(t, 0.002)


def notes(seconds, *what, space=(1.0, 0.2), out=0.35):
    """what: (sound, at, loud, side)"""
    x = room(seconds)
    for sound, at, loud, side in what:
        put(x, sound, at, loud, side)
    return end(hall(x, *space), out)


# ---- The sounds. Their notes are the four of GlOS: D A B F#
def sunrise():
    """Four glasses, one after the other, over a warm chord that opens like the sky on the wallpaper"""
    x = room(4.2)
    for f, side, loud in (("D3", 0, 0.20), ("A3", -0.4, 0.15), ("D4", 0.4, 0.13), ("F#4", 0.1, 0.08)):
        put(x, rubbed(hz(f), 3.7, 1.0, 1.9), 0.05, loud, side)
    for i, (f, side) in enumerate((("D4", -0.35), ("A4", 0.3), ("B4", -0.15), ("F#5", 0.2))):
        put(x, struck(hz(f), 1.9 - i * 0.1, 0.45), 0.10 + i * 0.21, 0.40 + 0.03 * i, side)
    put(x, struck(hz("A5"), 1.5, 0.3), 0.98, 0.16, -0.4)
    return end(hall(x, 2.2, 0.30), 0.9)


def ebb():
    x = room(2.4)
    for f, side, loud, long in (("F#5", 0.45, 0.13, 1.0), ("B4", -0.3, 0.19, 1.35), ("A4", 0.35, 0.19, 1.8), ("D4", -0.4, 0.20, 2.1), ("D3", 0, 0.09, 2.3)):
        put(x, rubbed(hz(f), long, 0.16, long - 0.25), 0, loud, side)
    put(x, struck(hz("D5"), 1.2, 0.2), 0.03, 0.16, 0)
    return end(hall(x, 1.7, 0.25), 0.7)


def dew():
    return notes(1.1, (drop(hz("A4"), 0.06), 0.005, 0.5, 0), (struck(hz("D6"), 0.55, 0.3), 0.07, 0.24, 0.15), (struck(hz("A5"), 0.5, 0.2), 0.07, 0.12, -0.15))


def thrice():
    return notes(1.7, *((struck(hz(f), long, 0.65), at, 0.5, side) for f, long, at, side in (("D5", 0.35, 0.005, 0), ("D5", 0.35, 0.16, 0), ("A5", 1.0, 0.32, 0))), (struck(hz("D4"), 1.0, 0.3), 0.32, 0.3, 0), space=(1.2, 0.22), out=0.5)


def no():
    return notes(0.7, (knock(hz("F#4"), 0.05), 0.005, 0.7, 0), space=(0.5, 0.12), out=0.2)


def drain():
    """The last water going down: bubbles quicker and lower, and a swirl"""
    x, at, step, f = room(1.9), 0.0, 0.10, hz("D6")
    r = rng
    while at < 1.25:
        put(x, drop(f * r.uniform(0.92, 1.08), 0.045), at, 0.32 * (1 - 0.3 * at), r.uniform(-0.5, 0.5))
        at += step * r.uniform(0.75, 1.2); step *= 0.93; f *= 0.925
        step = max(step, 0.045)
    put(x, blub(hz("D4"), 0.13, 0.55), at + 0.02, 0.6, 0)
    t = np.arange(int(1.4 * RATE)) / RATE
    put(x, band(noise(1.4), 300, 1100) * rise(t, 0.3) * rise(1.4 - t, 0.5) * (1 + 0.5 * np.sin(2 * np.pi * (4 * t + 3 * t * t))), 0, 0.10, 0)
    return end(hall(x, 0.8, 0.16), 0.3)


def pebble():
    return notes(0.55, (knock(hz("D5"), 0.035), 0.005, 0.5, 0), space=(0.4, 0.10), out=0.15)


def glasses(up):
    a, b = (("D5", "A5") if up else ("A5", "D5"))
    return notes(1.0, (struck(hz(a), 0.35, 0.4), 0.005, 0.45, -0.2), (struck(hz(b), 0.6, 0.4), 0.11, 0.45, 0.2), space=(0.8, 0.18), out=0.3)


def chime():
    return notes(2.1, *((struck(hz(f), long, 0.4), at, loud, side) for f, long, at, loud, side in (("D5", 0.8, 0.005, 0.36, -0.3), ("A5", 0.8, 0.20, 0.34, 0.3), ("F#5", 1.4, 0.40, 0.42, 0))), (struck(hz("D4"), 1.4, 0.2), 0.40, 0.2, 0), space=(1.4, 0.25), out=0.7)


def pulse(firm):
    """A slow heartbeat of glass: two beats, and three when it matters"""
    x = room(1.9 if firm else 1.5)
    for i in range(3 if firm else 2):
        put(x, struck(hz("D4"), 0.45, 0.45), 0.005 + i * 0.40, 0.62 if firm else 0.45, 0)
        put(x, struck(hz("A4"), 0.40, 0.35), 0.135 + i * 0.40, 0.44 if firm else 0.30, 0.1)
    return end(hall(x, 0.9, 0.18), 0.4)


def hush():
    """A soft breath of glass that opens, and one light touch"""
    x = room(1.7)
    for f, side, loud in (("D4", -0.3, 0.20), ("A4", 0.3, 0.20), ("B4", 0, 0.10)):
        put(x, rubbed(hz(f), 1.2, 0.22, 0.8), 0, loud, side)
    put(x, struck(hz("D5"), 0.8, 0.3), 0.20, 0.24, 0)
    return end(hall(x, 1.3, 0.25), 0.6)


def key(high, soft, side):
    """One round, low drop of warm water, for a key of the keyboard on the screen: short, and soft where it starts"""
    t = np.arange(int(0.3 * RATE)) / RATE
    tone = hz("D4") * high * (1 + 0.35 * (1 - np.exp(-t / 0.045)))
    x = room(0.3)
    put(x, np.sin(2 * np.pi * np.cumsum(tone) / RATE) * np.exp(-t / 0.030) * rise(t, 0.007), 0.001, 0.5 * soft, side)
    return end(hall(smooth(x, 2200), 0.3, 0.08), 0.12)


def keys(loud):
    """Five for letters, that differ a little, or fast typing sounds like a machine. All are as loud together as in fast typing."""
    how = {"a": (1.0, 1.0, -0.15), "b": (1.035, 0.92, 0.1), "c": (0.965, 0.97, 0.2), "d": (1.06, 0.88, -0.05), "e": (0.94, 0.94, 0), "space": (0.74, 1.05, 0), "delete": (0.84, 0.9, 0.25), "enter": (1.19, 1.05, 0.2)}
    all_ = {name: key(*h) for name, h in how.items()}
    n = int(0.16 * RATE)
    by = 10 ** ((loud - weigh(np.concatenate([x[:n] for x in all_.values()]))) / 20)
    for name, x in all_.items():
        write("key-" + name, (np.clip(x * by + (rng.random(x.shape) - rng.random(x.shape)) / 32768, -1, 1) * 32767).astype("<i2"))


def ready(x, wanted):
    """As loud as wanted, and in the numbers of a file"""
    x = x * 10 ** ((wanted - weigh(x)) / 20)
    return (np.clip(x + (rng.random(x.shape) - rng.random(x.shape)) / 32768, -1, 1) * 32767).astype("<i2")


def pair(one, two):
    return np.concatenate([one, np.zeros((int(0.35 * RATE), 2)), two]), len(one), len(two)


def write(name, x):
    with wave.open(os.path.join(HERE, f"sound-{name}.wav"), "wb") as file:
        file.setnchannels(2), file.setsampwidth(2), file.setframerate(RATE)
        file.writeframes(x.tobytes())


if __name__ == "__main__":
    for name, loud, build in (("sign-in", -20, sunrise), ("leave", -21, ebb), ("message", -24, dew), ("important", -21, thrice), ("no", -24, no),
                              ("trash", -25, drain), ("volume", -28, pebble), ("remind", -23, chime), ("ask", -24, hush)):
        rng = np.random.default_rng(7)
        write(name, ready(build(), loud))
    # Two that belong together are made together, so they are equally loud.
    for one, two, loud, build in (("plug-in", "plug-out", -25, lambda: (glasses(True), glasses(False))), ("battery", "battery-low", -22, lambda: (pulse(False), pulse(True)))):
        rng = np.random.default_rng(7)
        both, a, b = pair(*build())
        both = ready(both, loud)
        write(one, both[:a])
        write(two, both[-b:])
    rng = np.random.default_rng(7)
    keys(-27)
