"""Python port of Solar.swift, LandGrid.swift and WorldMapView.swift, to preview the complication.

Renders the 44 mm graphic-rectangular complication (171x54 pt, 2 px per pt) at 4 image pixels
per point, so each device pixel is a 2x2 block. It draws at 4x that and averages down: land on
whole pixels stays crisp, and the curve, marker and shading edges get smooth edges as on the watch.

Usage: python3 preview.py LandMask.swift out.png "2026-12-07T10:00:00Z" [lat lon] [--caption]
Needs Pillow and numpy.
"""
import base64
import math
import re
import sys
from datetime import datetime, timezone

import numpy as np
from PIL import Image, ImageDraw

# --- LandMask.swift: the fine land bitmap
mask_src = open(sys.argv[1]).read()
COLS = int(re.search(r"static let cols = (\d+)", mask_src).group(1))
ROWS = int(re.search(r"static let rows = (\d+)", mask_src).group(1))
MASK_TOP = float(re.search(r"latTop = ([-\d.]+)", mask_src).group(1))
MASK_BOT = float(re.search(r"latBottom = ([-\d.]+)", mask_src).group(1))
encoded = re.search(r'encoded = """(.*?)"""', mask_src, re.S).group(1)
bits = base64.b64decode("".join(encoded.split()))


def is_land(row, col):
    i = row * COLS + col
    return bits[i >> 3] & (0x80 >> (i & 7)) != 0


# --- MapProjection: Mercator rows, cut at 72°N and 52°S
LAT_TOP, LAT_BOT = 72.0, -52.0


def merc_y(lat):
    return math.log(math.tan(math.pi / 4 + lat * math.pi / 360))


Y_TOP, Y_BOT = merc_y(LAT_TOP), merc_y(LAT_BOT)


def fraction(lat):
    """0 at the map's top edge, 1 at its bottom; clamped."""
    return (Y_TOP - merc_y(min(LAT_TOP, max(LAT_BOT, lat)))) / (Y_TOP - Y_BOT)


def latitude(frac):
    y = Y_TOP - frac * (Y_TOP - Y_BOT)
    return math.degrees(2 * math.atan(math.exp(y)) - math.pi / 2)


def coverage(cols, rows):
    """Same as LandMask.coverage: the share of fine cells under each map cell that are land, 0-255."""
    cell = (MASK_TOP - MASK_BOT) / ROWS
    edges = [min(ROWS, max(0, math.floor((MASK_TOP - latitude(r / rows)) / cell + 0.5))) for r in range(rows + 1)]
    out = []
    for r in range(rows):
        i0 = min(edges[r], ROWS - 1)
        i1 = max(edges[r + 1], i0 + 1)
        for c in range(cols):
            j0, j1 = c * COLS // cols, (c + 1) * COLS // cols
            land = sum(is_land(i, j) for i in range(i0, i1) for j in range(j0, j1))
            total = (i1 - i0) * (j1 - j0)
            out.append((land * 255 + total // 2) // total)
    return out


when = datetime.fromisoformat(sys.argv[3].replace("Z", "+00:00")).astimezone(timezone.utc)
mlat, mlon = (float(sys.argv[4]), float(sys.argv[5])) if len(sys.argv) > 5 else (50.09, 14.42)
caption = "--caption" in sys.argv

# --- Solar (same formulas as Solar.swift)
doy = when.timetuple().tm_yday
hours = when.hour + when.minute / 60 + when.second / 3600
days = 366 if (when.year % 4 == 0 and (when.year % 100 != 0 or when.year % 400 == 0)) else 365
g = 2 * math.pi / days * (doy - 1 + (hours - 12) / 24)
eqt = 229.18 * (0.000075 + 0.001868 * math.cos(g) - 0.032077 * math.sin(g)
                - 0.014615 * math.cos(2 * g) - 0.040849 * math.sin(2 * g))
decl = (0.006918 - 0.399912 * math.cos(g) + 0.070257 * math.sin(g) - 0.006758 * math.cos(2 * g)
        + 0.000907 * math.sin(2 * g) - 0.002697 * math.cos(3 * g) + 0.00148 * math.sin(3 * g))
dec = math.degrees(decl)
sublon = ((-15 * (hours - 12) - eqt / 4) + 540) % 360 - 180
print(f"declination {dec:.2f}°, subsolar lon {sublon:.2f}°, eq.time {eqt:.2f} min")


def term_lat(lon):
    d = dec if abs(dec) >= 0.05 else math.copysign(0.05, dec or 1)
    return math.degrees(math.atan(-math.cos(math.radians(lon - sublon)) / math.tan(math.radians(d))))


# --- Canvas: 171x54 pt at 2 px per pt; S image pixels per point
W, H, SCALE, S = 171, 54, 2, 4
AA = 4                           # supersampling for smooth curve and marker edges
SI = S * AA                      # drawing pixels per point
PITCH_PX, DOT_PX = 1, 1          # WorldMapView.dotPitchPixels, .dotPixels
DAY, TWILIGHT, NIGHT = 0.6, 0.3, 0.11  # WorldMapView.dayAlpha, .twilightAlpha, .nightAlpha
ASPECT_W, ASPECT_H = 19, 6       # MapLayout.aspectWidth, .aspectHeight
img = Image.new("RGB", (W * SI, H * SI), "black")
d = ImageDraw.Draw(img)
orange = (255, 159, 10)

top = 0
if caption:
    lat_s = f"{abs(mlat):.4f}°{'N' if mlat >= 0 else 'S'} {abs(mlon):.4f}°{'E' if mlon >= 0 else 'W'}"
    d.text((0, 0), lat_s, fill=orange, font_size=13 * SI)
    top = 17

# --- MapLayout, in device pixels of the canvas below the caption
w_px, h_px = W * SCALE, (H - top) * SCALE
rows = h_px // PITCH_PX
cols = rows * ASPECT_W // ASPECT_H
if cols * PITCH_PX > w_px:
    cols = w_px // PITCH_PX
    rows = cols * ASPECT_H // ASPECT_W
ox, oy = (w_px - cols * PITCH_PX) // 2, top * SCALE + (h_px - rows * PITCH_PX) // 2
k = SI // SCALE  # drawing pixels per device pixel
print(f"land grid {cols}x{rows}, map {cols * PITCH_PX}x{rows * PITCH_PX} px at ({ox}, {oy})")


def X(lon):
    return (ox + (lon + 180) / 360 * cols * PITCH_PX) * k


def Y(lat):
    return (oy + fraction(lat) * rows * PITCH_PX) * k


# --- LandImage: white, opaque for full land, one cell per grid entry
def land_image():
    cov = coverage(cols, rows)
    solid = DOT_PX >= PITCH_PX
    inset = (PITCH_PX - DOT_PX) // 2
    im = Image.new("L", (cols * PITCH_PX, rows * PITCH_PX), 0)
    px = im.load()
    for r in range(rows):
        for c in range(cols):
            v = cov[r * cols + c]
            if solid:
                level = v
            elif v * 3 >= 255:
                level = 255
            else:
                continue
            for y in range(r * PITCH_PX + inset, r * PITCH_PX + inset + DOT_PX):
                for x in range(c * PITCH_PX + inset, c * PITCH_PX + inset + DOT_PX):
                    px[x, y] = level
    return im


# --- Solar.darkArc and MapLayout.darkSide: where the sun is lower than t degrees
def dark_arc(lon, t):
    r = math.pi / 180
    a = math.sin(dec * r)
    b = math.cos(dec * r) * math.cos((lon - sublon) * r)
    rr = math.hypot(a, b)
    if rr < 1e-9:
        return 0.0, 0.0
    m = -90 - math.degrees(math.atan2(b, a))
    if m <= -180:
        m += 360
    q = -math.sin(t * r) / rr
    w = 0.0 if q >= 1 else math.degrees(math.acos(max(-1.0, q)))
    return m, w


def dark_side(t, steps=120):
    hi, lo = [], []
    for i in range(steps + 1):
        lon = -180 + 360 * i / steps
        m, w = dark_arc(lon, t)
        hi.append((X(lon), Y(min(LAT_TOP, max(LAT_BOT, m + w)))))
        lo.append((X(lon), Y(min(LAT_TOP, max(LAT_BOT, m - w)))))
    return hi + lo[::-1]


# --- drawLand: the land image at night opacity over the whole map, then again where the sun is
# higher than -12° and 0°, at the steps that stack (as 1 - (1 - a)(1 - b)) to twilight and day.
mw, mh = cols * PITCH_PX * k, rows * PITCH_PX * k
land = np.asarray(land_image().resize((mw, mh), Image.NEAREST), dtype=float) / 255
value = land * NIGHT
for t, step in ((-12, (TWILIGHT - NIGHT) / (1 - NIGHT)), (0, (DAY - TWILIGHT) / (1 - TWILIGHT))):
    dark = Image.new("L", img.size, 0)
    ImageDraw.Draw(dark).polygon(dark_side(t), fill=255)
    lit = 1 - np.asarray(dark.crop((ox * k, oy * k, ox * k + mw, oy * k + mh)), dtype=float) / 255
    value += (1 - value) * land * step * lit
grey = Image.fromarray(np.round(value * 255).astype(np.uint8))
img.paste(Image.merge("RGB", (grey, grey, grey)), (ox * k, oy * k))
d = ImageDraw.Draw(img)

pts = [(X(lon), Y(term_lat(lon))) for lon in (-180 + 3 * i for i in range(121))]
d.line(pts, fill=orange, width=int(1.5 * SI), joint="curve")

px, py = X(mlon), Y(mlat)
d.ellipse([px - 2.25 * SI, py - 2.25 * SI, px + 2.25 * SI, py + 2.25 * SI], fill="black")
d.ellipse([px - 1.25 * SI, py - 1.25 * SI, px + 1.25 * SI, py + 1.25 * SI], fill=orange)

img.resize((W * S, H * S), Image.BOX).save(sys.argv[2])
