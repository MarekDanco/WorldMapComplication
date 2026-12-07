#!/usr/bin/env bash
# Rebuild, re-sign and reinstall World Map on the watch.
#
# A free Apple ID signs apps for 7 days only; after that the watch won't launch the app and the
# complication stops updating. Run this any time before then: it installs as an update, so the
# complication stays on the face and the saved location is kept.
#
# Before running: plug the iPhone in over USB and unlock it; keep the watch unlocked and nearby.
# Usage: tools/renew.sh        (from anywhere)
set -euo pipefail

cd "$(dirname "$0")/.."
XTOOL_WATCH="${XTOOL_WATCH:-$HOME/xtool-watch}"
STATE="$XTOOL_WATCH/.watchos"
APP=xtool/WorldMap.app

# Swift is installed with swiftly, which may not be on PATH in every shell.
if ! command -v swift >/dev/null && [ -f "$HOME/.local/share/swiftly/env.sh" ]; then
    . "$HOME/.local/share/swiftly/env.sh"
fi

if command -v idevice_id >/dev/null && [ -z "$(idevice_id -l 2>/dev/null)" ]; then
    echo "No iPhone found over USB. Plug it in, unlock it, and check that usbmuxd is running." >&2
    exit 1
fi

echo "== Build"
# Release: debug Swift is many times slower, which made the app lag while ClockKit
# redrew the 144-entry timeline after a location update.
xtool dev build -c release

# LLD on arm64_32 spills 4 zero bytes into the first word of __data (see Package.swift).
# If the guard isn't first there, the build would crash on launch, so don't install it.
llvm_nm="$(dirname "$(command -v swift)")/llvm-nm"
first_data=$("$llvm_nm" -n -m "$APP/WorldMap" | grep -m1 '(__DATA,__data)' || true)
if [[ "$first_data" != *_world_map_lld_guard* ]]; then
    echo "Stopped: _world_map_lld_guard is not the first symbol in __data, so this build" >&2
    echo "would crash on the watch. First __data symbol: ${first_data:-none}" >&2
    exit 1
fi

echo "== Sign"
xtool dev sign-watch "$APP" --device-info "$STATE/device.json"

echo "== Install"
"$STATE/venv/bin/python" "$XTOOL_WATCH/tools/watchos/watch_device.py" \
    --state-directory "$STATE" --install "$APP"

expiry=$(grep -a -A1 '<key>ExpirationDate</key>' "$APP/embedded.mobileprovision" \
    | sed -n 's/.*<date>\(.*\)<\/date>.*/\1/p')
echo
echo "Renewed. This signing expires ${expiry:-in 7 days} (UTC); run tools/renew.sh again before then."
