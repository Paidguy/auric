#!/usr/bin/env bash
# Packages and strictly verifies a clean, unsigned, PKZIP 2.0 iOS .ipa from an .xcarchive.
# Uses ios/scripts/build_clean_ipa.py (pure PKZIP 2.0: zero data descriptors, zero ZIP64,
# zero extra fields, zero __MACOSX forks, zero broken symlinks) so marmelroy/Zip (minizip),
# Feather, ESign, KSign, AltStore, SideStore, Sideloadly, and TrollStore extract cleanly
# without `Zip.ZipError error 1` (unzipFail).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCHIVE_PATH="${1:-build/Auric.xcarchive}"
OUTPUT_IPA="${2:-Auric.ipa}"
EXPECTED_BUNDLE_ID="${3:-com.paidguy.auric}"
EXPECTED_EXECUTABLE="${4:-Auric}"

if [ ! -d "$ARCHIVE_PATH" ]; then
  echo "❌ Archive not found at: $ARCHIVE_PATH" >&2
  exit 1
fi

APP_PATH="$(find "$ARCHIVE_PATH/Products/Applications" -maxdepth 1 -name '*.app' -print -quit)"
if [ -z "$APP_PATH" ] || [ ! -d "$APP_PATH" ]; then
  echo "❌ No .app bundle found inside $ARCHIVE_PATH/Products/Applications" >&2
  exit 1
fi

APP_NAME="$(basename "$APP_PATH")"
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/auric-ipa-stage.XXXXXX")"
cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

STAGED_APP="$STAGE_DIR/$APP_NAME"

echo "Staging $APP_NAME cleanly (stripping resource forks & extended attributes)..."
if command -v ditto >/dev/null 2>&1; then
  ditto --norsrc "$APP_PATH" "$STAGED_APP"
else
  cp -a "$APP_PATH" "$STAGED_APP"
fi

if command -v xattr >/dev/null 2>&1; then
  xattr -cr "$STAGED_APP" || true
fi
find "$STAGED_APP" \( -name '.DS_Store' -o -name '._*' -o -name '__MACOSX' -o -name '_CodeSignature' -o -name 'embedded.mobileprovision' -o -name 'SC_Info' \) -exec rm -rf {} +

# Verify Info.plist integrity and expanded build settings
INFO_PLIST="$STAGED_APP/Info.plist"
if [ ! -f "$INFO_PLIST" ]; then
  echo "❌ Missing Info.plist inside $STAGED_APP" >&2
  exit 1
fi

plutil -lint "$INFO_PLIST"

XML_PLIST="$(plutil -convert xml1 -o - "$INFO_PLIST")"
if printf '%s' "$XML_PLIST" | grep -q '\$('; then
  echo "❌ Unexpanded Xcode build variable found in packaged Info.plist:" >&2
  printf '%s\n' "$XML_PLIST" | grep '\$(' >&2
  exit 1
fi

read_plist_key() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$INFO_PLIST" 2>/dev/null || true
}

ACTUAL_BUNDLE_ID="$(read_plist_key CFBundleIdentifier)"
ACTUAL_EXECUTABLE="$(read_plist_key CFBundleExecutable)"
ACTUAL_PKG_TYPE="$(read_plist_key CFBundlePackageType)"
ACTUAL_MIN_OS="$(read_plist_key MinimumOSVersion)"
ACTUAL_PLATFORM="$(read_plist_key DTPlatformName)"

echo "Info.plist verified:"
echo "  CFBundleIdentifier : $ACTUAL_BUNDLE_ID"
echo "  CFBundleExecutable : $ACTUAL_EXECUTABLE"
echo "  CFBundlePackageType: $ACTUAL_PKG_TYPE"
echo "  MinimumOSVersion   : $ACTUAL_MIN_OS"
echo "  DTPlatformName     : $ACTUAL_PLATFORM"

if [ "$ACTUAL_BUNDLE_ID" != "$EXPECTED_BUNDLE_ID" ]; then
  echo "❌ Expected CFBundleIdentifier '$EXPECTED_BUNDLE_ID', got '$ACTUAL_BUNDLE_ID'" >&2
  exit 1
fi
if [ "$ACTUAL_EXECUTABLE" != "$EXPECTED_EXECUTABLE" ]; then
  echo "❌ Expected CFBundleExecutable '$EXPECTED_EXECUTABLE', got '$ACTUAL_EXECUTABLE'" >&2
  exit 1
fi
if [ "$ACTUAL_PKG_TYPE" != "APPL" ]; then
  echo "❌ Expected CFBundlePackageType 'APPL', got '$ACTUAL_PKG_TYPE'" >&2
  exit 1
fi
if [ "$ACTUAL_PLATFORM" != "iphoneos" ]; then
  echo "❌ Expected DTPlatformName 'iphoneos' (device build), got '$ACTUAL_PLATFORM'" >&2
  exit 1
fi

# Verify main Mach-O executable exists, is executable, and targets arm64
EXEC_PATH="$STAGED_APP/$ACTUAL_EXECUTABLE"
if [ ! -s "$EXEC_PATH" ]; then
  echo "❌ Main executable missing or empty at: $EXEC_PATH" >&2
  exit 1
fi
chmod +x "$EXEC_PATH"

ARCHS="$(lipo -archs "$EXEC_PATH" 2>/dev/null || file "$EXEC_PATH")"
echo "  Binary architectures: $ARCHS"
if ! printf '%s' "$ARCHS" | grep -q 'arm64'; then
  echo "❌ Main executable does not contain arm64 iOS slice: $ARCHS" >&2
  exit 1
fi

# Verify compiled asset catalog exists
if [ ! -f "$STAGED_APP/Assets.car" ]; then
  echo "❌ Compiled Assets.car missing from $STAGED_APP (AppIcon/AccentColor not compiled)" >&2
  exit 1
fi

# Build strict PKZIP 2.0 IPA (zero data descriptors, zero ZIP64, zero extra fields)
# and run byte-level Local Header + Central Directory + CRC verification
OUTPUT_ABS="$(cd "$(dirname "$OUTPUT_IPA")" && pwd)/$(basename "$OUTPUT_IPA")"
python3 "$SCRIPT_DIR/build_clean_ipa.py" "$STAGED_APP" "$OUTPUT_ABS" "$ACTUAL_EXECUTABLE"

# Cross-verify with Info-ZIP `unzip` as an independent second parser
if command -v unzip >/dev/null 2>&1; then
  unzip -tq "$OUTPUT_ABS"
fi

# Write SHA-256 checksum sidecar for download integrity verification
if command -v shasum >/dev/null 2>&1; then
  (cd "$(dirname "$OUTPUT_ABS")" && shasum -a 256 "$(basename "$OUTPUT_ABS")" > "$(basename "$OUTPUT_ABS").sha256")
  cat "${OUTPUT_ABS}.sha256"
fi

ls -lh "$OUTPUT_ABS"
echo "✓ Successfully packaged and verified clean PKZIP 2.0 IPA: $OUTPUT_IPA"
