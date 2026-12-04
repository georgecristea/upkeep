#!/usr/bin/env bash
set -euo pipefail

# Signs an app bundle inside-out: nested helpers and frameworks first, the app last. No --deep:
# Sparkle's helpers must each be signed on their own (Sparkle's documentation says so).
#
#   scripts/sign-app.sh <App.app> <identity> <entitlements> [--release]
#
# --release adds Apple's secure timestamp, which notarization requires (needs the network).

APP="$1"; IDENTITY="$2"; ENTITLEMENTS="$3"
FLAGS=(--force --sign "$IDENTITY" --options runtime)
if [[ "${4:-}" == "--release" ]]; then FLAGS+=(--timestamp); fi

sign() { codesign "${FLAGS[@]}" "$@" >/dev/null; }

for framework in "$APP"/Contents/Frameworks/*.framework "$APP"/Contents/lib/*.framework; do
    [[ -d "$framework" ]] || continue
    # Sparkle's installer tool and updater app come first (Versions/? skips the Current symlink).
    for helper in "$framework"/Versions/?/Autoupdate "$framework"/Versions/?/Updater.app; do
        if [[ -e "$helper" ]]; then sign "$helper"; fi
    done
    sign "$framework"
done
sign --entitlements "$ENTITLEMENTS" "$APP"
