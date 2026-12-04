#!/usr/bin/env bash
set -euo pipefail

# Writes the Sparkle update feed (dist/appcast.xml) for one update archive.
#
#   scripts/make-appcast.sh <App-version.zip> <url where the zip will be downloaded from>
#
# The archive is signed with the EdDSA update key in the login keychain (created once with
# Sparkle's generate_keys; the public half is SUPublicEDKey in Info.plist).

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ZIP="$1"; URL="$2"
PLIST="$ROOT_DIR/Packaging/Info.plist"
read_plist() { /usr/libexec/PlistBuddy -c "Print $1" "$PLIST"; }
NAME="$(read_plist CFBundleName)"

SIGN_UPDATE="$(find "$ROOT_DIR/.build/artifacts" -path "*Sparkle/bin/sign_update" | head -n 1)"
[[ -x "$SIGN_UPDATE" ]] || { echo "Sparkle's sign_update not found; run swift build first." >&2; exit 1; }
SIGNATURE="$("$SIGN_UPDATE" "$ZIP")"  # sparkle:edSignature="…" length="…"
[[ "$SIGNATURE" == *edSignature* ]] || { echo "Signing the update failed: $SIGNATURE" >&2; exit 1; }

cat > "$ROOT_DIR/dist/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>$NAME</title>
    <item>
      <title>$NAME $(read_plist CFBundleShortVersionString)</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$(read_plist CFBundleVersion)</sparkle:version>
      <sparkle:shortVersionString>$(read_plist CFBundleShortVersionString)</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(read_plist LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
      <enclosure url="$URL" $SIGNATURE type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML
echo "Wrote $ROOT_DIR/dist/appcast.xml"
