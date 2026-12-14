# World Map complication — context for Claude Code

Hobby project: a custom complication for an **Apple Watch Series 5** (watchOS 10, arm64_32),
built entirely on **Ubuntu** with a free Apple ID. It replaces the large World Clock
complication in the bottom slot of the **Modular Compact** face: keep the world map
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
  (`tools/make_mask.py` → `Sources/WorldMap/LandMask.swift`, base64). `LandMask.coverage` (`LandGrid.swift`)
  turns it into each map cell's land share, on whole device pixels.
- **Full resolution (2026-12-14, on the wrist for the user to judge):** land is solid at 342×108 px on the
  44 mm complication, each pixel's opacity following its land share (anti-aliased coastlines; hard ones looked
  worse). Before, it was dots: 3 px pitch, 2 px dots, 114×36, a dot being land at ≥ ⅓ (¼ before 2026-12-14).
  `dotPitchPixels = 3, dotPixels = 2` in `WorldMapView` still gives that dotted map. The user asked why the
  dots were so coarse; they were only there to copy Apple's World Clock look. Land opacity is day 0.6,
  twilight 0.3, night 0.11: about the same light (so OLED power) as the dots' 0.85/0.45/0.18, which lit 4
  pixels in 9. 0.72/0.36/0.14 and the old values were shown in previews as brighter options.
- Projection (2026-12-14): Mercator rows over 72°N–52°S (`MapProjection` in `LandGrid.swift`); columns
  stay evenly spaced. The user wanted Europe bigger: it is 16×14 dots (now ~48×42 px), up from 16×9 on the earlier
  equirectangular map, and Africa is shorter. Africa lies right under Europe, so widening Europe widens
  Africa too; only rows can favour Europe. The user saw and turned down "lens" projections (more rows
  and/or columns around Europe) and Mercator with extra rows at 52°N, in favour of plain Mercator.
  The bitmap still covers 78°N–58°S, so the crop can move within that without regenerating it.
  At full resolution the user found the bottom "empty", saw 72°N–45°S, 72°N–40°S and 75°N–40°S (land
  filling the bottom edge), and still kept 72°N–52°S (2026-12-14).
- Map shape: the map keeps the 44 mm complication's own 19:6 shape, which flattens Mercator's shapes
  to about 70 % of their height. With the coordinates line on, the map shrinks (228×72 px) instead
  of flattening.
- `tools/preview.py` is a Python port of the rendering; its land coverage matches the Swift code's exactly,
  and its dark-side arcs to 1e-5° (checked 2026-12-14 by compiling the Swift on Linux). Its equirectangular version matched Apple's own World Clock map on 2026-12-05 09:58 UTC.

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
  rectangles. From 2026-12-07 `drawLand` filled runs of same-shade dots with a tiled one-dot image (at most 223
  rectangles per entry); the user reported it seemed to work, but the blanks were intermittent, so that isn't proof.
  Since 2026-12-14 (full resolution) each entry is three `.tiledImage` fills of one cached land image (`LandImage`,
  342×108 RGBA, white, opacity = land share): the whole map at night opacity, then the parts where the sun is above
  −12° and above 0° (`MapLayout.litSide`, even-odd, 247 points) at opacities that stack to twilight and day.
  Unknown: how ClockKit's archive stores the image (per entry or shared; WidgetKit rejects images larger than about
  the widget's own pixel area, and this one is exactly that). If it goes blank, suspect the image first.
- **On a tinted face, only opacity counts.** watchOS keeps each pixel's opacity and paints it white or in the face
  colour, so anything drawn dark shows up bright: the first full-res build darkened night with translucent black
  shapes, and the user saw the night side white (2026-12-14). Encode brightness as the opacity of white.
- The same build drew the land with `ctx.draw(image, in:)`, and the user found the complication smaller on the face
  (fine in the app). The tiled-image fill had kept the dotted map's size, so the land now uses that; not yet confirmed.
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
