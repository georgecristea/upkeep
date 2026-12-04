#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Upkeep"
APP_DIR="$ROOT_DIR/dist/$APP_NAME.app"
BUILD_ARTIFACT_DIR="$ROOT_DIR/builds/latest"
BUILD_ARTIFACT_ZIP="$BUILD_ARTIFACT_DIR/$APP_NAME.app.zip"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$ROOT_DIR"

if swift build -c release --arch arm64 --arch x86_64; then
    # Ask SwiftPM: the universal output folder moved between toolchains, and a hard-coded
    # path silently picks up a stale build.
    BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
    BINARY_PATH="$BIN_DIR/$APP_NAME"
else
    echo "Universal build failed; falling back to host-architecture release build." >&2
    swift build -c release
    BIN_DIR="$(swift build -c release --show-bin-path)"
    BINARY_PATH="$BIN_DIR/$APP_NAME"
fi

if [[ ! -f "$BINARY_PATH" ]]; then
    echo "Could not find built binary at $BINARY_PATH" >&2
    exit 1
fi

if [[ "$APP_DIR" != "$ROOT_DIR/dist/$APP_NAME.app" ]]; then
    echo "Refusing to package unexpected app path: $APP_DIR" >&2
    exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BINARY_PATH" "$MACOS_DIR/$APP_NAME"
cp "$ROOT_DIR/Packaging/Info.plist" "$CONTENTS_DIR/Info.plist"
chmod +x "$MACOS_DIR/$APP_NAME"

# App icon: prebuilt .icns, or generate it with the Swift renderer (brand gradient + symbol).
ICON_SRC="$ROOT_DIR/Packaging/Upkeep.icns"
if [[ ! -f "$ICON_SRC" ]]; then
    swift "$ROOT_DIR/scripts/make-icon.swift" "$ROOT_DIR"
    iconutil -c icns "$ROOT_DIR/Packaging/Upkeep.iconset" -o "$ICON_SRC"
    rm -rf "$ROOT_DIR/Packaging/Upkeep.iconset"
fi
if [[ -f "$ICON_SRC" ]]; then
    cp "$ICON_SRC" "$RESOURCES_DIR/Upkeep.icns"
fi

# Sparkle (self-updates) lives in Contents/Frameworks. Its XPC services are only needed by sandboxed
# apps, and Sparkle's documentation allows removing them otherwise.
if [[ -d "$BIN_DIR/Sparkle.framework" ]]; then
    mkdir -p "$CONTENTS_DIR/Frameworks"
    ditto "$BIN_DIR/Sparkle.framework" "$CONTENTS_DIR/Frameworks/Sparkle.framework"
    rm -rf "$CONTENTS_DIR/Frameworks/Sparkle.framework/Versions/B/XPCServices" \
        "$CONTENTS_DIR/Frameworks/Sparkle.framework/XPCServices"
    if ! otool -l "$MACOS_DIR/$APP_NAME" | grep -q "@executable_path/../Frameworks"; then
        install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/$APP_NAME"
    fi
fi

# Base signature. Honors CODE_SIGN_IDENTITY (set by notarize.sh for a Developer ID build);
# otherwise uses an Apple Development cert if present, falling back to ad-hoc (local use only).
if command -v codesign >/dev/null 2>&1; then
    SIGN_IDENTITY="${CODE_SIGN_IDENTITY:-}"
    # Developer ID first: the one identity that is the same on every Mac and in every release,
    # so local and released builds share their permission grants.
    if [[ -z "$SIGN_IDENTITY" ]]; then
        SIGN_IDENTITY="$(
            security find-identity -v -p codesigning |
                sed -n 's/.*"\(Developer ID Application:.*\)".*/\1/p' |
                head -n 1
        )"
    fi
    if [[ -z "$SIGN_IDENTITY" ]] && command -v security >/dev/null 2>&1; then
        SIGN_IDENTITY="$(
            security find-identity -v -p codesigning |
                sed -n 's/.*"\(Apple Development:.*\)".*/\1/p' |
                head -n 1
        )"
    fi
    SIGN_IDENTITY="${SIGN_IDENTITY:--}"
    "$ROOT_DIR/scripts/sign-app.sh" "$APP_DIR" "$SIGN_IDENTITY" "$ROOT_DIR/Packaging/Upkeep.entitlements"
fi

mkdir -p "$BUILD_ARTIFACT_DIR"
rm -f "$BUILD_ARTIFACT_ZIP"
(
    cd "$ROOT_DIR/dist"
    zip -qry -X "$BUILD_ARTIFACT_ZIP" "$APP_NAME.app"
)

echo "Packaged $APP_DIR"
echo "Wrote $BUILD_ARTIFACT_ZIP"
