"""Python port of Solar.swift, LandGrid.swift and WorldMapView.swift, to preview the complication.

Renders the 44 mm graphic-rectangular complication (171x54 pt, 2 px per pt) at 4 image pixels
per point, so each device pixel is a 2x2 block. It draws at 4x that and averages down: dots on
whole pixels stay crisp, and the curve and marker get smooth edges as on the watch.

Usage: python3 preview.py LandMask.swift out.png "2026-12-07T10:00:00Z" [lat lon] [--caption]
Needs Pillow.
"""
import base64
import math
import re
import sys
from datetime import datetime, timezone

from PIL import Image, ImageDraw

# --- LandMask.swift: the fine land bitmap
mask_src = open(sys.argv[1]).read()
COLS = int(re.search(r"static let cols = (\d+)", mask_src).group(1))
ROWS = int(re.search(r"static let rows = (\d+)", mask_src).group(1))
lat_top = float(re.search(r"latTop = ([-\d.]+)", mask_src).group(1))
lat_bot = float(re.search(r"latBottom = ([-\d.]+)", mask_src).group(1))
encoded = re.search(r'encoded = """(.*?)"""', mask_src, re.S).group(1)
bits = base64.b64decode("".join(encoded.split()))


def is_land(row, col):
    i = row * COLS + col
    return bits[i >> 3] & (0x80 >> (i & 7)) != 0


def grid(dot_cols, dot_rows):
    """Same as LandMask.grid: a dot is land when at least a quarter of the cells under it are."""
    out = []
    for r in range(dot_rows):
        i0, i1 = r * ROWS // dot_rows, (r + 1) * ROWS // dot_rows
        for c in range(dot_cols):
            j0, j1 = c * COLS // dot_cols, (c + 1) * COLS // dot_cols
            land = sum(is_land(i, j) for i in range(i0, i1) for j in range(j0, j1))
            out.append(land * 4 >= (i1 - i0) * (j1 - j0))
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


def altitude(lat, lon):
    r = math.pi / 180
    s = math.sin(lat * r) * math.sin(dec * r) + math.cos(lat * r) * math.cos(dec * r) * math.cos((lon - sublon) * r)
    return math.degrees(math.asin(max(-1, min(1, s))))


def term_lat(lon):
    d = dec if abs(dec) >= 0.05 else math.copysign(0.05, dec or 1)
    return math.degrees(math.atan(-math.cos(math.radians(lon - sublon)) / math.tan(math.radians(d))))


# --- Canvas: 171x54 pt at 2 px per pt; S image pixels per point
W, H, SCALE, S = 171, 54, 2, 4
AA = 4                           # supersampling for smooth curve and marker edges
SI = S * AA                      # drawing pixels per point
PITCH_PX, DOT_PX = 3, 2          # WorldMapView.dotPitchPixels, .dotPixels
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
inset = (PITCH_PX - DOT_PX) // 2
k = SI // SCALE  # drawing pixels per device pixel
print(f"dot grid {cols}x{rows}, map {cols * PITCH_PX}x{rows * PITCH_PX} px at ({ox}, {oy})")


def X(lon):
    return (ox + (lon + 180) / 360 * cols * PITCH_PX) * k


def Y(lat):
    lat = min(lat_top, max(lat_bot, lat))
    return (oy + (lat_top - lat) / (lat_top - lat_bot) * rows * PITCH_PX) * k


def grey(a):
    v = int(255 * a)
    return (v, v, v)


land = grid(cols, rows)
for r in range(rows):
    lat = lat_top - (r + 0.5) * (lat_top - lat_bot) / rows
    for c in range(cols):
        if not land[r * cols + c]:
            continue
        lon = -180 + (c + 0.5) * 360 / cols
        alt = altitude(lat, lon)
        col = grey(0.85) if alt > 0 else grey(0.45) if alt > -12 else grey(0.18)
        x, y = ox + c * PITCH_PX + inset, oy + r * PITCH_PX + inset
        d.rectangle([x * k, y * k, (x + DOT_PX) * k - 1, (y + DOT_PX) * k - 1], fill=col)

pts = [(X(lon), Y(term_lat(lon))) for lon in (-180 + 3 * i for i in range(121))]
d.line(pts, fill=orange, width=int(1.5 * SI), joint="curve")

px, py = X(mlon), Y(mlat)
d.ellipse([px - 2.25 * SI, py - 2.25 * SI, px + 2.25 * SI, py + 2.25 * SI], fill="black")
d.ellipse([px - 1.25 * SI, py - 1.25 * SI, px + 1.25 * SI, py + 1.25 * SI], fill=orange)

img.resize((W * S, H * S), Image.BOX).save(sys.argv[2])
