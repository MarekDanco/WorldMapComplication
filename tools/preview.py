"""Python port of Solar.swift + WorldMapView.swift, to preview the complication.

Usage: python3 preview.py LandMask.swift out.png "2026-12-05T09:58:00Z" [lat lon] [--caption]
"""
import math
import re
import sys
from datetime import datetime, timezone

from PIL import Image, ImageDraw

mask_src = open(sys.argv[1]).read()
rows_text = [r for r in re.findall(r'"([#.]+)"', mask_src) if len(r) > 8]
lat_top = float(re.search(r"latTop = ([-\d.]+)", mask_src).group(1))
lat_bot = float(re.search(r"latBottom = ([-\d.]+)", mask_src).group(1))
grid = [[ch == "#" for ch in r] for r in rows_text]
rows, cols = len(grid), len(grid[0])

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


# --- Render at 4x of the 44 mm graphic-rectangular size (171 x 54 pt)
S = 4
W, H = 171, 54
img = Image.new("RGB", (W * S, H * S), "black")
d = ImageDraw.Draw(img)
orange = (255, 159, 10)

top = 0
if caption:
    lat_s = f"{abs(mlat):.4f}°{'N' if mlat >= 0 else 'S'} {abs(mlon):.4f}°{'E' if mlon >= 0 else 'W'}"
    d.text((0, 0), lat_s, fill=orange, font_size=13 * S)
    top = 17
mh = H - top
cw, ch = W / cols, mh / rows
dot = min(cw, ch) * 0.62


def X(lon):
    return (lon + 180) / 360 * W


def Y(lat):
    return top + (lat_top - lat) / (lat_top - lat_bot) * mh


def grey(a):
    v = int(255 * a)
    return (v, v, v)


for r in range(rows):
    lat = lat_top - (r + 0.5) * (lat_top - lat_bot) / rows
    for c in range(cols):
        if not grid[r][c]:
            continue
        lon = -180 + (c + 0.5) * 360 / cols
        alt = altitude(lat, lon)
        col = grey(0.85) if alt > 0 else grey(0.45) if alt > -12 else grey(0.18)
        cx, cy = (c + 0.5) * cw, top + (r + 0.5) * ch
        d.rectangle([(cx - dot / 2) * S, (cy - dot / 2) * S, (cx + dot / 2) * S, (cy + dot / 2) * S], fill=col)

pts = []
for i in range(121):
    lon = -180 + 360 * i / 120
    lat = min(lat_top, max(lat_bot, term_lat(lon)))
    pts.append((X(lon) * S, Y(lat) * S))
d.line(pts, fill=orange, width=int(1.5 * S))

px, py = X(mlon), Y(min(lat_top, max(lat_bot, mlat)))
d.ellipse([(px - 2.25) * S, (py - 2.25) * S, (px + 2.25) * S, (py + 2.25) * S], fill="black")
d.ellipse([(px - 1.25) * S, (py - 1.25) * S, (px + 1.25) * S, (py + 1.25) * S], fill=orange)

img.save(sys.argv[2])
