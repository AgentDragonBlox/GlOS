# Draws the boot name and its water from name.json, for the start-up menu and the boot screen:  python boot.py
import io, json, math, os, tarfile
from PIL import Image, ImageDraw
here = os.path.dirname(os.path.abspath(__file__)); out = os.path.join(here, "../packages/glos-system")
d = json.load(open(os.path.join(here, "name.json"))); W, O = d["width"], d["o"]
SS = 4  # drawn this much larger, then made smooth
def fill(im, rings, k, dx, dy):
    for ring, colour in [(rings[0], 255)] + [(r, 0) for r in rings[1:]]: ImageDraw.Draw(im).polygon([((x + dx) * k, (y + dy) * k) for x, y in ring], fill=colour)
def smooth(im, size): return im.resize(size, Image.LANCZOS)
def white(mask): im = Image.new("RGBA", mask.size, (255, 255, 255, 0)); im.putalpha(mask); return im
def name(width):  # the letters and the empty O
    k = width / W; size = (width, round(53 * k)); big = Image.new("L", (size[0] * SS, size[1] * SS), 0); K = k * SS
    for g in d["letters"]: fill(big, g, K, 0, 8.5)
    e = ImageDraw.Draw(big); c = lambda r: [(O + 22 - r) * K, (30.5 - r) * K, (O + 22 + r) * K, (30.5 + r) * K]
    e.ellipse(c(22), fill=255); e.ellipse(c(13.6), fill=0)
    return smooth(big, size)
R = 15  # under the ring, so no seam shows
def water(px, rise, turn):  # what is inside the O; rise 0 low, 1 full; turn in degrees
    k = px * SS / (2 * R); big = Image.new("L", (px * SS, px * SS), 0); a = math.radians(turn); down = 17 * (1 - rise); pts = []
    for x, y in d["water"]:
        u, v = x - 22, y - 22; pts.append(((u * math.cos(a) - v * math.sin(a) + R) * k, (u * math.sin(a) + v * math.cos(a) + down + R) * k))
    ImageDraw.Draw(big).polygon(pts, fill=255)
    bowl = Image.new("L", big.size, 0); ImageDraw.Draw(bowl).ellipse([0, 0, *big.size], fill=255)
    return smooth(Image.composite(big, Image.new("L", big.size, 0), bowl), (px, px))
if __name__ == "__main__":
    wide = 1386; px = round(2 * R * wide / W); FPS, RISE, SWAY = 30, 4.5, 3.0
    def ease(t):  # cubic-bezier(.4, 0, .3, 1), as drawn
        lo, hi = 0, 1
        for _ in range(30):
            s = (lo + hi) / 2; x = 3 * (1 - s) ** 2 * s * .4 + 3 * (1 - s) * s * s * .3 + s ** 3
            lo, hi = (s, hi) if x < t else (lo, s)
        return 3 * (1 - s) * s * s + s ** 3
    def swing(t): t = t % SWAY / SWAY; return 5 * math.sin(2 * math.pi * t)
    with tarfile.open(os.path.join(out, "boot-pictures.tar.gz"), "w:gz") as tar:
        def add(n, im):
            b = io.BytesIO(); im.save(b, "PNG", optimize=True); i = tarfile.TarInfo("boot/" + n); i.size = b.tell(); b.seek(0); tar.addfile(i, b); return i.size
        total = add("name.png", white(name(wide))); n = round(RISE * FPS)
        for f in range(n): total += add(f"rise-{f}.png", white(water(px, ease(f / n), swing(f / FPS))))
        for f in range(round(SWAY * FPS)): total += add(f"sway-{f}.png", white(water(px, 1, swing((n + f) / FPS))))
        # Where the password of a locked disk is typed: a slim piece of dark glass, and a dot for each letter.
        h, w = 100, 674; big = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0)); shape = Image.new("L", big.size, 0); rim = Image.new("L", big.size, 0)
        ImageDraw.Draw(shape).rounded_rectangle([0, 0, w * SS - 1, h * SS - 1], h * SS // 2, fill=255)
        rim.paste(shape); ImageDraw.Draw(rim).rounded_rectangle([10, 10, w * SS - 11, h * SS - 11], h * SS // 2 - 10, fill=0)
        down = Image.linear_gradient("L").resize(big.size); inner = down.point(lambda v: round(18 + 22 * (1 - v / 255) ** 2)); edge = down.point(lambda v: round(70 + 120 * (1 - v / 255) ** 1.6 + 40 * (v / 255) ** 6))
        a = Image.composite(edge, inner, rim); a = Image.composite(a, Image.new("L", big.size, 0), shape); big = Image.new("RGBA", big.size, (225, 240, 255, 0)); big.putalpha(a); total += add("field.png", smooth(big, (w, h)))
        for z in range(6, 41, 2): d1 = Image.new("L", (z * 16, z * 16), 0); ImageDraw.Draw(d1).ellipse([4, 4, z * 16 - 5, z * 16 - 5], fill=255); total += add(f"dot-{z}.png", white(smooth(d1, (z, z))))
    print("pictures", total // 1024, "KB; the O is", px, "wide")
    menu = Image.new("RGB", (900, 620), 0); m = name(260); w = water(round(2 * R * 260 / W), 1, 0); k = 260 / W
    m.paste(Image.new("L", w.size, 255), (round((O + 22 - R) * k), round((30.5 - R) * k)), w); menu.paste(Image.merge("RGB", (m, m, m)), ((900 - 260) // 2, 40)); menu.save(os.path.join(out, "start-menu.png"), optimize=True)
    t = name(693); w = water(round(2 * R * 693 / W), .8, 3); t.paste(Image.new("L", w.size, 255), (round((O + 22 - R) * 693 / W), round((30.5 - R) * 693 / W)), w); t.save(os.path.join(os.environ.get("TEMP", "/tmp"), "boot-look.png"))
