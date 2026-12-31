# Makes the map on the installer's globe: globe-map.py countries.geojson
# From Natural Earth, "Admin 0 countries" at 1:50m (public domain). Needs numpy and Pillow. Run it again only when the map changes.
#   globe-land.png   red: how much of a dot is land. Green: how much is a coast or a border
#   globe-ids.png    which country a dot belongs to, as a number. 0 is the sea
#   globe-ids.txt    the same for finding out where somebody clicked: first the country codes in the order of their numbers,
#                    then one line for each quarter degree from north to south: "number*how many dots" from west to east
import json, sys
import numpy as np
from PIL import Image, ImageDraw

W, H, BIG = 2048, 1024, 4
codes, areas = [""], []
for f in json.load(open(sys.argv[1], encoding="utf-8"))["features"]:
    p, g = f["properties"], f["geometry"]
    code = p["ISO_A2_EH"] if p["ISO_A2_EH"] not in ("-99", "XK") else "" # these have no zone of their own, so the nearest city counts
    if not code or code not in codes: codes.append(code)
    n = len(codes) - 1 if not code else codes.index(code)
    for rings in [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]:
        r = np.array(rings[0]); x, y = r[:, 0], r[:, 1]
        areas.append((abs(np.dot(x, np.roll(y, 1)) - np.dot(y, np.roll(x, 1))), n, rings))
assert len(codes) < 256
areas.sort(key=lambda a: -a[0]) # small ones last, so what lies inside another country stays visible

def numbers(w, h):
    im = Image.new("L", (w, h)); d = ImageDraw.Draw(im)
    at = lambda ring: [((x + 180) / 360 * w, (90 - y) / 180 * h) for x, y in ring]
    for _, n, rings in areas:
        d.polygon(at(rings[0]), fill=n, outline=n)
        for hole in rings[1:]: d.polygon(at(hole), fill=0)
    return im

big = numbers(W * BIG, H * BIG)
lines = Image.new("L", big.size); d = ImageDraw.Draw(lines)
for _, _, rings in areas:
    for ring in rings:
        for (x0, y0), (x1, y1) in zip(ring, ring[1:]):
            if abs(x0) > 179.99 and abs(x1) > 179.99 or y0 < -89.9 or y1 < -89.9: continue # where the map is cut open
            d.line([((x + 180) / 360 * W * BIG, (90 - y) / 180 * H * BIG) for x, y in ((x0, y0), (x1, y1))], fill=255, width=11)
land = Image.fromarray(((np.array(big) > 0) * 255).astype("uint8"))
soft = lambda im: im.resize((W, H), Image.BOX)
Image.merge("RGB", (soft(land), soft(lines), Image.new("L", (W, H)))).save("globe-land.png", optimize=True)
big.resize((W, H), Image.NEAREST).save("globe-ids.png", optimize=True)

rows = np.array(numbers(1440, 720))
with open("globe-ids.txt", "w", newline="\n") as out:
    print(",".join(codes), file=out)
    for row in rows:
        cuts = np.flatnonzero(np.diff(row)) + 1
        print(",".join(f"{part[0]}*{len(part)}" for part in np.split(row, cuts)), file=out)
missing = [c for i, c in enumerate(codes) if c and i not in rows]
print(len(codes) - 1, "countries, too small to click:", missing)
