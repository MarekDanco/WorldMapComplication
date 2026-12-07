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
  and is saved in UserDefaults. The default is Prague (50.09 N, 14.42 E). A tap listens
  until a fix is within 30 m, or for 60 s at most (best fix kept), then turns GPS off.
  Coordinates show 4 decimals (about 11 m).
- Land mask: Natural Earth 110m land as a 720×272 bitmap in 0.5° cells, 78°N–58°S
  (`tools/make_mask.py` → `Sources/WorldMap/LandMask.swift`, base64). The dot grid is built when
  drawing (`LandGrid.swift`): 3 px pitch, 2 px dots, on whole device pixels, which gives 114×36
  dots on the 44 mm complication. The earlier fixed grid had a fractional pitch (96×32 in 342 px)
  and smeared half the dots. A dot is land if ≥ 25 % of the fine cells under it are.
- Map shape: the map keeps the 44 mm complication's own 19:6 shape. That stretches continents
  about 20 % sideways versus equirectangular, which the user accepted (2026-12-07) over cropping to
  72°N–42°S. With the coordinates line on, the map shrinks (76×24 dots) instead of flattening.
- `tools/preview.py` is a Python port of the rendering. It matched Apple's own
  World Clock map on 2026-12-05 09:58 UTC.

## Toolchain
- xtool fork with watchOS support: `https://github.com/oacevedo/xtool`, branch
  `feat/experimental-watchos`. Read its `Documentation/xtool.docc/WatchOS.md` and
  `tools/watchos/README.md` first. That branch's sign-in gets HTTP 403 (Android anisette, blocked
  by Apple). Use branch `watchos-on-upstream` instead: the fork's commits on upstream main.
  It is checked out in `~/xtool-watch` and published on the user's fork
  `https://github.com/MarekDanco/xtool` (remote `mine`; `origin` there is Oscar's fork).
- Build: `xtool dev build -c release` (default triple `arm64_32-apple-watchos`, correct for Series 5).
  Use release, as `tools/renew.sh` does: the debug build made the app lag after a location update
  while ClockKit redrew the timeline (fixed 2026-12-07).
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
- **Works on the wrist (2026-12-07):** pairing, `sign-watch` and `--install` all worked from Ubuntu
  to the Series 5 / watchOS 10.6.2. The app launches, and the ClockKit complication from the
  single-target app shows up in the face editor and on Modular Compact. So no WidgetKit fallback is needed.
- Linux quirk: the first `--pair` stops with `BadDevError` after the pairing has already
  succeeded (usbmuxd refuses `SavePairRecord` for the watch UDID); rerun without `--pair`. See README step 2.
- **LLD bug on arm64_32 (found 2026-12-07):** the SDK's linker, `ld64.lld`, writes each lazy symbol
  pointer as 8 bytes with a 4-byte stride, so 4 zero bytes spill into the first word of `__data`.
  It zeroed `ComplicationController`'s first field offset, `init` overwrote `isa`, and every launch
  crashed (SIGSEGV at 0x10 in `objc_retain`). LLD refuses `-fixup_chains` for arm64_32. Workaround:
  the `LLDGuard` C target is a zero word that `Support/lld-order.txt` puts first in `__data`.
  `-u` is needed because SwiftPM hands it to the linker as an archive. Check after linking with
  `llvm-nm -n xtool/WorldMap.app/WorldMap | grep lld_guard` (it should be the first `__data` symbol).
- Keep each complication view cheap. ClockKit draws a view for every timeline entry (144), and
  debug builds (`-Onone`) are many times slower. On 2026-12-07, building the dot grid for every view (about 200,000
  bitmap reads; roughly 10 ms on x86, much slower on the S5) left the complication **blank with
  no crash report**. `LandMask.grid` now caches per size.
- ClockKit also **archives** each entry's SwiftUI drawing and hands it to the face (the SDK exports
  `CLKComplicationTemplateSwiftUIArchiveErrorDomain`), so size matters as well as speed. The complication sometimes fell
  back to its name and dashes until a reload from the app (2026-12-07; the app wasn't killed, and the watch had no reports).
  Suspected cause: ClockKit rebuilding the timeline in the background (about 4 s of CPU) and failing on 144 × 1,431 dot
  rectangles. `drawLand` now fills runs of same-shade dots with a tiled one-dot image (`DotTile`): at most 223 rectangles
  per entry, with the same pixels (checked in Python against the per-dot code). Installed 2026-12-07 14:49; the user
  reports it seems to work, but the blanks were intermittent, so that isn't proof yet.
  The app's "Complication requests" list (`RequestLog`) shows ClockKit's recent calls, to tell next time whether it asked just before going blank.
- Watch logs from Linux: `syslog_relay` and `os_trace_relay` streaming return nothing through the companion proxy,
  and the log-archive download breaks off (`ConnectionTerminatedError`). The process list (`OsTraceService.get_pid_list`) works.
- Crash logs: `com.apple.crashreportcopymobile` works through the companion proxy (pymobiledevice3's
  `CrashReportsManager` on a `WatchConnection`); symbolize with the toolchain's `llvm-symbolizer`
  (`__TEXT` vmaddr is 0x4000).
- xtool registers free-account bundle IDs as `XTL-<account prefix>.<bundleID>`, so `com.marek.WorldMap` can't clash.
- Tinted faces: watchOS greys the whole view and colours only views marked `.complicationForeground()`
  (from the `_ClockKit_SwiftUI` overlay; needs `import ClockKit`). `WorldMapView` puts the curve,
  marker and caption in the foreground, drawn white when `complicationRenderingMode == .tinted`.

## Next steps
1. Done 2026-12-05: Swift 6.4.3, the xtool port (`watchos-on-upstream`), `xtool setup` with the Xcode 27.2 SDK,
   and the first `xtool dev build`.
2. Done 2026-12-07: paired the watch, enabled Developer Mode, signed, installed, and added the complication to the face.
3. Done 2026-12-07: tinted-face colours, precise GPS fix, 96×32 map, and the LLD workaround, all confirmed on the wrist.
4. Renew with `tools/renew.sh` before the free profile expires (7 days after each signing). The user runs it
   manually when they remember (they turned down automatic renewal and a paid account on 2026-12-07).

## Privacy
`.watchos/` (pairing keys, watch UDID) and signed builds must never be committed or shared.
