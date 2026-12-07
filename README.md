# World Map complication (Apple Watch Series 5, built on Ubuntu)

A graphic-rectangular complication for Modular Compact's bottom slot: the dotted
world map with live day/night shading, the orange day/night curve, a dot for your
location, and **no text line** (coordinates can be switched on in the app).

- Pure maths, no network: sun position via NOAA formulas, 24 h of timeline
  entries every 10 minutes, so it costs almost nothing on battery.
- Location is only read when you tap **Use current location** in the app.
  GPS works in airplane mode. The default until then is Prague.
- Built with ClockKit (in-app), because the Linux toolchain can't build
  WidgetKit extensions for watchOS yet. ClockKit still works on watchOS 10.

## What you need

| Thing | Notes |
|---|---|
| Ubuntu, x86_64 or arm64 | |
| Swift 6.4+ | <https://swift.org/install/linux> |
| `usbmuxd`, `python3-venv` | `sudo apt install usbmuxd python3-venv git` |
| `Xcode_27*.xip` | Free download with your Apple ID: <https://developer.apple.com/download/all/?q=Xcode>. Big (several GB). |
| iPhone + USB cable | The watch is reached *through* the iPhone. |
| Free Apple ID | Apps signed with it expire after **7 days**; re-sign and reinstall. |

## 1. Build the watchOS-capable xtool fork

Upstream xtool only does iOS. Oscar Acevedo's branch adds watchOS builds,
watch signing and a Python helper that installs straight onto the watch.

> **Sign-in fails on the fork's branch as published (checked 2026-12-05).** It predates upstream's
> fix for Apple's block on Android anisette, so `xtool setup` stops with HTTP 403 at
> `startMachineProvisioning`. The working build here is a local branch, `watchos-on-upstream`
> in `~/xtool-watch`: the fork's two watch commits cherry-picked onto upstream `main` (27c3022),
> with 7 conflicts resolved by hand. Sign-in then gets anisette data from the third-party server
> `mac-ani.jkcoxson.com`. Your password still goes only to Apple.

```bash
git clone -b feat/experimental-watchos https://github.com/oacevedo/xtool.git ~/xtool-watch
cd ~/xtool-watch
swift build --product xtool -c release
# Symlink, don't copy: the binary loads libXADI.so from its own folder.
ln -sfn ~/xtool-watch/.build/release/xtool ~/.local/bin/xtool
xtool setup          # login mode 1 (Password) for a free Apple ID, then the path to Xcode_27*.xip
swift sdk list       # should list "darwin"
```

The SDK must include `WatchOS.platform`. The default (non-`--slim`) SDK install
keeps it.

## 2. Prepare the watch (once)

Plug in the iPhone and unlock it. Tap **Trust**. Keep the watch unlocked and next to it.

```bash
cd ~/xtool-watch
python3 -m venv .watchos/venv
.watchos/venv/bin/pip install -r tools/watchos/requirements.txt
.watchos/venv/bin/python tools/watchos/watch_device.py --pair --device-info .watchos/device.json
```

Accept the **Trust** prompt on the watch (rerun if it takes > 30 s).

> **On Linux the first `--pair` ends with `Deployment stopped: BadDevError` even though pairing worked
> (seen 2026-12-07).** pymobiledevice3 saves the pair record to `.watchos/watch-pairing/` first, then
> also hands it to usbmuxd under the watch's UDID but the iPhone's device ID. Linux usbmuxd rejects
> that mismatch (Apple's Windows service doesn't). If the `.plist` is there, just rerun without
> `--pair`: `… watch_device.py --device-info .watchos/device.json`. It should print `"watch_connected": true`.

Then:

```bash
.watchos/venv/bin/python tools/watchos/watch_device.py --reveal-developer-mode
```

On the watch, go to **Settings → Privacy & Security → Developer Mode**. Turn it on, restart, and confirm the prompt that appears after the restart.

`.watchos/` holds private pairing keys and your watch's UDID. Don't commit or share it.

## 3. Build, sign, install

First edit `bundleID` in `xtool.yml` so it is unique to you. Then:

```bash
cd /path/to/WorldMapComplication
xtool dev build                       # default triple arm64_32-apple-watchos = right for Series 5
xtool dev sign-watch xtool/WorldMap.app --device-info ~/xtool-watch/.watchos/device.json
~/xtool-watch/.watchos/venv/bin/python ~/xtool-watch/tools/watchos/watch_device.py \
    --state-directory ~/xtool-watch/.watchos --install xtool/WorldMap.app
```

On the watch, open **World Map** once. Tap **Use current location** and allow
access. Then long-press the face → **Edit** → complications → bottom slot → **World Map**.

**Every 7 days**, rerun the `sign-watch` and `--install` lines.

## Tweaking

- Dot density and map extent: `python3 tools/make_mask.py land110.geojson Sources/WorldMap/LandMask.swift 96 32 78 -58`
  (cols, rows, top lat, bottom lat). Get the land outlines from
  `https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_110m_land.geojson`.
- Preview without a watch: `python3 tools/preview.py Sources/WorldMap/LandMask.swift out.png 2026-12-05T09:58:00Z [lat lon] [--caption]`
  (needs `pip install pillow`).
- Colours: the properties at the top of `WorldMapView`.

## Known risks (untested combination)

- **The linker has a bug on arm64_32** (LLD, which the Linux Darwin SDK uses; seen 2026-12-07).
  It can zero the first 4 bytes of the app's `__data`, which crashes the app at launch. The
  `LLDGuard` target and the linker flags in `Package.swift` work around it. Keep them if you
  copy this project as a template for another arm64_32 watch app.

- The fork's watch install was validated from **Windows** on an Ultra 2 (arm64).
  Linux USB and Series 5 (arm64_32, watchOS 10) haven't been tested by anyone yet.
- ClockKit-only complications in a single-target watch app should work on watchOS 10,
  but this hasn't been verified on a device. If World Map doesn't show up in the
  complication list, tell Claude. The fallback is adding WidgetKit-extension support to the fork.
- The Swift code compiles cleanly against the Xcode 27.2 SDK for `arm64_32` (checked 2026-12-05).
  ClockKit, including the SwiftUI full-view template, is still in that SDK.
