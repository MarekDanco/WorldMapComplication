# World Map complication for Apple Watch, built on Linux

![The complication at 4× scale: world map, day/night shading, the terminator curve and a location marker over Prague](tools/preview-example.png)

A watch-face complication that shows a world map with live day and night shading,
the curve where the two meet, and a dot for your location. It is meant for the large
bottom slot of the **Modular Compact** face. It replaces Apple's World Clock complication
and drops its text line ("PRA 10:58, +0HRS"). Coordinates can be shown instead, if you
want them.

The whole app is built, signed and installed from **Ubuntu**, with a free Apple ID and
no Mac.

## Features

- **Full-resolution map.** Land is drawn on every pixel of the slot (342×108 on a 44 mm watch),
  with smooth coastlines, and shows day, twilight and night by brightness. Its brightness is set to
  give off about as much light as the earlier dotted map, so it costs no more battery on the OLED screen.
- **More room for Europe.** The rows follow the Mercator projection, cut at 72°N and 52°S, so
  Europe is about half again as tall as on a plain latitude–longitude map, and Africa is shorter.
- **No network and almost no battery.** The sun's position is computed on the watch
  (NOAA's low-precision formulas). The complication gets 24 hours of map states at
  10-minute steps up front, so it never wakes the app in the background.
- **Location on demand.** The GPS runs only when you tap **Use current location** in the app.
  It works in airplane mode. The app listens until it has a fix within 30 m (60 s at most),
  then switches the GPS off. Until then the default location is Prague.
- **Follows the face colour.** On a single-colour face the curve, the marker and the
  coordinates take the face's colour, and the land stays grey. On a multicolour face the curve
  is orange.
- **Optional coordinates**, to 4 decimals (about 11 m). Switch them on in the app.

## Status

Works on an Apple Watch Series 5 (44 mm, watchOS 10.6.2), installed from Ubuntu
through an iPhone over USB. Checked on the wrist on 2026-12-07; the full-resolution map
on 2026-12-14.

- **Series 5 is the target.** It is `arm64_32` and its last watchOS is 10. Newer watches
  should work in principle but haven't been tried.
- **The app uses ClockKit, not WidgetKit.** The Linux toolchain can't build the app extension
  that WidgetKit complications need. ClockKit is deprecated, but it still works on watchOS 10,
  and its complications live in the app itself.
- **Free Apple ID signatures last 7 days.** See [Renewing every 7 days](#renewing-every-7-days).
- **The slot has a fixed size.** The face decides where the complication goes and how big it
  is: 171×54 points on Modular Compact on a 44 mm watch. The map has that shape and fills it
  edge to edge; the empty space below it belongs to the face.

## Requirements

| What | Notes |
|---|---|
| Ubuntu, x86_64 or arm64 | Tested on Ubuntu 26.04. |
| Swift 6.4+ | <https://swift.org/install/linux> (swiftly works). |
| `usbmuxd`, `libimobiledevice-utils`, `python3-venv`, `git` | `sudo apt install usbmuxd libimobiledevice-utils python3-venv git` |
| `Xcode_27*.xip` | Free with an Apple ID: <https://developer.apple.com/download/all/?q=Xcode>. Several GB. |
| iPhone paired with the watch, and a USB cable | The PC reaches the watch through the iPhone. |
| Apple ID | A free one is enough. |

## Setup

### 1. xtool with watchOS support

[xtool](https://github.com/xtool-org/xtool) builds and signs Apple apps on Linux, but only for iOS.
Oscar Acevedo's branch [`feat/experimental-watchos`](https://github.com/oacevedo/xtool/tree/feat/experimental-watchos)
adds watchOS builds, watch signing and a Python helper that installs onto the watch.

As published, that branch can't sign in. It predates upstream's fix for Apple blocking
Android-based anisette data, so `xtool setup` fails with HTTP 403 at `startMachineProvisioning`.
Branch [`watchos-on-upstream`](https://github.com/MarekDanco/xtool/tree/watchos-on-upstream)
combines the two. It is upstream xtool `main` at `27c3022` with the branch's two watch commits
cherry-picked onto it (`6efdb80` and `c46cd6a`), plus a one-line import fix.

```bash
git clone -b watchos-on-upstream https://github.com/MarekDanco/xtool.git ~/xtool-watch
cd ~/xtool-watch
swift build --product xtool -c release
ln -sfn ~/xtool-watch/.build/release/xtool ~/.local/bin/xtool   # a symlink, so a rebuild updates it
xtool setup        # login mode 1 (password) for a free Apple ID, then the path to Xcode_27*.xip
swift sdk list     # should list "darwin"
```

Sign-in gets its anisette data from the third-party server `mac-ani.jkcoxson.com`.
Your password still goes only to Apple. Don't use the `--slim` SDK option: it drops the
`WatchOS.platform` this app needs.

### 2. Pair the watch (once)

Plug in the iPhone, unlock it and tap **Trust**. Keep the watch unlocked and nearby.

```bash
cd ~/xtool-watch
python3 -m venv .watchos/venv
.watchos/venv/bin/pip install -r tools/watchos/requirements.txt
.watchos/venv/bin/python tools/watchos/watch_device.py --pair --device-info .watchos/device.json
```

Accept the **Trust** prompt on the watch. On Linux this command then stops with
`Deployment stopped: BadDevError`, but pairing has worked (see
[Troubleshooting](#troubleshooting)). Run it again without `--pair`:

```bash
.watchos/venv/bin/python tools/watchos/watch_device.py --device-info .watchos/device.json
.watchos/venv/bin/python tools/watchos/watch_device.py --reveal-developer-mode
```

The first command should print `"watch_connected": true`. On the watch, open
**Settings → Privacy & Security → Developer Mode**, turn it on, restart, and confirm
the prompt that appears after the restart.

`.watchos/` holds private pairing keys and the watch's UDID. Never commit or share it.

### 3. Build, sign and install

Change `bundleID` in `xtool.yml` to something of your own. Then, with the iPhone plugged
in and the watch unlocked:

```bash
tools/renew.sh
```

The script builds the app, signs it for your watch and installs it.

On the watch, open **World Map** once, tap **Use current location** and allow access.
Then long-press the face, tap **Edit**, swipe to the complications, tap the bottom slot
and choose **World Map**.

## Renewing every 7 days

With a free Apple ID, Apple's signature lasts 7 days. After that the watch won't open
the app and the complication stops updating. To renew, run the same script again, with
the iPhone plugged in and the watch unlocked:

```bash
tools/renew.sh
```

It takes about a minute. It installs as an update, so the complication stays on the face
and your saved location is kept. At the end it prints the new expiry date. A paid Apple
Developer account ($99/year) signs for a year instead.

## Customising

- **Colours and brightness:** the properties at the top of `WorldMapView` in
  `Sources/WorldMap/WorldMapView.swift`. Set brightness with opacity, never with dark colours: on a
  single-colour face watchOS keeps only each pixel's opacity, so anything dark shows up bright.
- **Dotted map:** the land is drawn at full resolution, every device pixel. For a dotted map like
  Apple's, set `dotPitchPixels = 3` and `dotPixels = 2` in `WorldMapView` (dot spacing and size, in
  device pixels), and raise the opacities to about 0.85, 0.45 and 0.18. The map keeps one shape
  (19:6) and shrinks when the coordinates line is on.
- **Projection and map extent:** the map uses Mercator rows, which make Europe taller than an
  equirectangular map would, cut at 72°N and 52°S. Both are in `MapProjection` in
  `Sources/WorldMap/LandGrid.swift` (mirror a change in `tools/preview.py`). The land bitmap covers
  78°N–58°S; to go beyond that, download the land outlines from
  `https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_110m_land.geojson`,
  install `shapely` (version 2), then run
  `python3 tools/make_mask.py ne_110m_land.geojson Sources/WorldMap/LandMask.swift 0.5 78 -58`.
  The arguments are the cell size in degrees, the top latitude and the bottom latitude.
- **Preview without a watch:** after `pip install pillow numpy`, run
  `python3 tools/preview.py Sources/WorldMap/LandMask.swift out.png 2026-12-07T10:00:00Z [lat lon] [--caption]`.
  It is a Python port of the drawing code and renders at 4× the 44 mm size.

## Troubleshooting

- **`BadDevError` on the first `--pair`.** pymobiledevice3 saves the pairing record to
  `.watchos/watch-pairing/` first. It then also hands the record to usbmuxd, under the watch's
  UDID but the iPhone's device ID. Linux usbmuxd rejects that mismatch; Apple's Windows service
  accepts it. If the `.plist` file is there, pairing worked.
- **The app crashes at launch (linker bug).** LLD, the linker in the Linux Darwin SDK, has a bug
  on `arm64_32`. It writes each lazy symbol pointer as 8 bytes with a 4-byte stride, so 4 zero
  bytes spill into the first word of `__data`. The `LLDGuard` target and the linker flags in
  `Package.swift` put a spare zero word there, and `tools/renew.sh` refuses to install a build
  without it. Keep these if you reuse this project for another `arm64_32` watch app.
- **The app won't open after a week.** The signature has expired. Run `tools/renew.sh`.
- **The status says "Approximate … Precise Location is off".** The app was only allowed
  your approximate location. Turn on **Precise Location** for World Map in the watch's
  location settings.
- **Other crashes.** The watch's crash reports can be read over the same connection, with
  pymobiledevice3's `CrashReportsManager` on a `WatchConnection` from the xtool fork's
  `tools/watchos/`. Symbolize the addresses with the toolchain's `llvm-symbolizer`. The app's
  `__TEXT` segment starts at `0x4000`.

## Project layout

| Path | What |
|---|---|
| `Sources/WorldMap/ComplicationController.swift` | ClockKit data source: the 24-hour timeline |
| `Sources/WorldMap/WorldMapView.swift` | SwiftUI drawing of the map, the curve and the marker |
| `Sources/WorldMap/Solar.swift` | Sun position (NOAA formulas) |
| `Sources/WorldMap/LocationStore.swift` | GPS fix on request, saved settings |
| `Sources/WorldMap/LandMask.swift` | Generated land bitmap (`tools/make_mask.py`) |
| `Sources/WorldMap/LandGrid.swift` | Projection, and the bitmap turned into a pixel-exact land image |
| `Sources/LLDGuard/`, `Support/lld-order.txt` | Workaround for the linker bug |
| `Support/Info.plist`, `xtool.yml` | App metadata and xtool config |
| `tools/renew.sh` | Build, sign and install |
| `tools/preview.py`, `tools/make_mask.py` | Preview renderer and mask generator |

## Credits

- [xtool](https://github.com/xtool-org/xtool) and
  [Oscar Acevedo's watchOS branch](https://github.com/oacevedo/xtool/tree/feat/experimental-watchos).
- [pymobiledevice3](https://github.com/doronz88/pymobiledevice3), which talks to the watch through the iPhone.
- Land outlines from [Natural Earth](https://www.naturalearthdata.com/) (public domain).
- Sun position from NOAA's general solar position calculations.
