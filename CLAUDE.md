# World Map complication — context for Claude Code

Hobby project: a custom complication for an **Apple Watch Series 5** (watchOS 10, arm64_32),
built entirely on **Ubuntu** with a free Apple ID. It replaces the large World Clock
complication in the bottom slot of the **Modular Compact** face: keep the dotted world map
and the day/night curve, but drop the useless "PRA 10:58, +0HRS" text line.
Coordinates can optionally be shown (toggle in the app).

The user keeps the watch in Low Power Mode + airplane mode, so: no network, minimal battery.

## Design decisions (already made)
- **ClockKit, not WidgetKit.** The Linux toolchain (xtool fork below) can't build app
  extensions for watchOS yet, and WidgetKit complications need one. ClockKit's
  `CLKComplicationTemplateGraphicRectangularFullView` (SwiftUI) lives in the app itself.
  ClockKit is deprecated but works on watchOS 10, which is the last release for Series 5.
- Sun position is computed locally (NOAA low-precision formulas, `Solar.swift`).
  The timeline covers 24 h at 10-minute steps, so there are no background refreshes.
- Location comes from GPS only when the user taps "Use current location" in the app,
  and is saved in UserDefaults. The default is Prague (50.09 N, 14.42 E).
- Land mask: Natural Earth 110m land rasterised to 72×24 cells, 78°N–58°S
  (`tools/make_mask.py` → `Sources/WorldMap/LandMask.swift`).
- `tools/preview.py` is a Python port of the rendering. It matched Apple's own
  World Clock map on 2026-12-05 09:58 UTC.

## Toolchain
- xtool fork with watchOS support: `https://github.com/oacevedo/xtool`, branch
  `feat/experimental-watchos`. Read its `Documentation/xtool.docc/WatchOS.md` and
  `tools/watchos/README.md` first. That branch's sign-in gets HTTP 403 (Android anisette, blocked
  by Apple). Use the local branch `watchos-on-upstream` in `~/xtool-watch` instead: the fork's
  commits on upstream main.
- Build: `xtool dev build` (default triple `arm64_32-apple-watchos`, correct for Series 5).
- Sign: `xtool dev sign-watch xtool/WorldMap.app --device-info <.watchos/device.json>`.
- Install: `tools/watchos/watch_device.py --install …` from the fork (pymobiledevice3 11.31.0,
  through the USB-connected iPhone, which needs `usbmuxd`).
- Free Apple ID → re-sign and reinstall every 7 days.
- Full setup steps are in README.md.

## Status
- **First build compiled clean on 2026-12-05**, with no errors, no warnings and no source changes:
  Swift 6.4.3, Xcode 27.2 SDK, `arm64_32`. The bundle has `MinimumOSVersion` 10.0, and the ObjC
  class name is plain `ComplicationController`.
- The watchOS 27.2 SDK still ships ClockKit, plus the `_ClockKit_SwiftUI` cross-import overlay that
  provides `CLKComplicationTemplateGraphicRectangularFullView`. Apple marks ClockKit "to be
  deprecated", so it causes no warnings.
- Not yet tested by anyone: the fork's install from Linux (it was validated from Windows on an
  Ultra 2), and running on an arm64_32 / watchOS 10 device.
- Biggest unknown: whether a ClockKit complication from a single-target watch app appears in the
  face editor. If it doesn't, the fallback is adding watchOS app-extension (WidgetKit) support to the fork.

## Next steps
1. Done 2026-12-05: Swift 6.4.3, the xtool port (`watchos-on-upstream`), `xtool setup` with the Xcode 27.2 SDK,
   and the first `xtool dev build`.
2. Pair the watch and enable Developer Mode (README step 2).
3. Sign, install, add the complication to the face, and check it on the wrist.

## Privacy
`.watchos/` (pairing keys, watch UDID) and signed builds must never be committed or shared.
