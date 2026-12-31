# Draws digits.png: how far every point is from the edge of each figure, 0 to 9 and the colon. digits.frag makes glass of it.
#   python digits.py InterVariable.ttf digits.png      (needs Pillow, numpy and scipy; only when the figures should change)
# Red counts inwards up to 18 dots, green outwards up to 24. A figure is 128 dots high, in a place of 160 by 176.
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt as far
F, W, H, HIGH, ROUND = 8, 160, 176, 128, 6.5 # ROUND: a thin figure grown by this much has round ends, like poured glass
font = ImageFont.truetype(sys.argv[1], 1600)
font.set_variation_by_axes([32, 560])
sheet = np.zeros((H, W * 11, 4), np.uint8); sheet[..., 3] = 255
top, low = font.getbbox("8", anchor="ls")[1::2]
size = 1600 * (HIGH - 2 * ROUND) * F / (low - top)
font = ImageFont.truetype(sys.argv[1], round(size)); font.set_variation_by_axes([32, 560])
_, top, _, low = font.getbbox("8", anchor="ls")
for n, c in enumerate("0123456789:"):
    im = Image.new("L", (W * F, H * F)); d = ImageDraw.Draw(im)
    if c == ":":
        r = 11.5 * F - ROUND * F
        for y in (-27, 27): d.ellipse([W * F / 2 - r, H * F / 2 + y * F - r, W * F / 2 + r, H * F / 2 + y * F + r], fill=255)
    else:
        left, _, right, _ = font.getbbox(c, anchor="ls")
        d.text((W * F / 2 - (left + right) / 2, H * F / 2 - (top + low) / 2), c, font=font, fill=255, anchor="ls")
    a = np.asarray(im) > 127
    grown = far(~a) <= ROUND * F
    s = (far(~grown) - far(grown)) / F # outside is above 0
    s = s.reshape(H, F, W, F).mean((1, 3))
    sheet[:, n * W:(n + 1) * W, 0] = np.clip(-s / 18 * 255, 0, 255).round()
    sheet[:, n * W:(n + 1) * W, 1] = np.clip(s / 24 * 255, 0, 255).round()
Image.fromarray(sheet).save(sys.argv[2], optimize=True)
