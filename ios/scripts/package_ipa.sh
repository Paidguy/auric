#!/usr/bin/env bash
# Packages and strictly verifies a clean, unsigned iOS .ipa from an .xcarchive.
# Avoids macOS ditto --sequesterRsrc (__MACOSX AppleDouble junk) and deprecated
# codesign --deep mutations that cause AltStore, SideStore, Sideloadly, and
# TrollStore to reject IPAs as corrupt.

set -euo pipefail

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

PAYLOAD_DIR="$STAGE_DIR/Payload"
STAGED_APP="$PAYLOAD_DIR/$APP_NAME"
mkdir -p "$PAYLOAD_DIR"

echo "Staging $APP_NAME cleanly (stripping resource forks & extended attributes)..."
if command -v ditto >/dev/null 2>&1; then
  ditto --norsrc "$APP_PATH" "$STAGED_APP"
else
  cp -a "$APP_PATH" "$STAGED_APP"
fi

# Strip all macOS extended attributes, AppleDouble files, and Finder metadata
if command -v xattr >/dev/null 2>&1; then
  xattr -cr "$STAGED_APP" || true
fi
find "$PAYLOAD_DIR" \( -name '.DS_Store' -o -name '._*' -o -name '__MACOSX' \) -exec rm -rf {} +

# Remove any partial/unsigned signature folders or provisioning profiles so sideloaders
# (AltStore, SideStore, Sideloadly, Feather, ESign, TrollStore) sign cleanly from scratch
find "$STAGED_APP" \( -name '_CodeSignature' -o -name 'embedded.mobileprovision' -o -name 'SC_Info' \) -exec rm -rf {} +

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

# Package standard universal ZIP (.ipa) with ZERO __MACOSX or OS-specific extra fields
OUTPUT_ABS="$(cd "$(dirname "$OUTPUT_IPA")" && pwd)/$(basename "$OUTPUT_IPA")"
rm -f "$OUTPUT_ABS"

(
  cd "$STAGE_DIR"
  COPYFILE_DISABLE=1 zip -qr -y -9 -X "$OUTPUT_ABS" Payload
)

# Strict post-packaging verification of the generated .ipa archive
echo "Verifying ZIP structure and CRCs for $OUTPUT_IPA..."
unzip -tq "$OUTPUT_ABS"

ZIP_ENTRIES="$(zipinfo -1 "$OUTPUT_ABS")"
if printf '%s\n' "$ZIP_ENTRIES" | grep -qE '(^__MACOSX/|/\.DS_Store$|/\._)'; then
  echo "❌ Found forbidden macOS metadata entries inside $OUTPUT_IPA!" >&2
  exit 1
fi

if printf '%s\n' "$ZIP_ENTRIES" | grep -qv '^Payload/'; then
  echo "❌ Found top-level entries outside Payload/ inside $OUTPUT_IPA!" >&2
  printf '%s\n' "$ZIP_ENTRIES" | grep -v '^Payload/' >&2
  exit 1
fi

for REQUIRED_ENTRY in \
  "Payload/$APP_NAME/Info.plist" \
  "Payload/$APP_NAME/$ACTUAL_EXECUTABLE" \
  "Payload/$APP_NAME/Assets.car"; do
  if ! printf '%s\n' "$ZIP_ENTRIES" | grep -Fxq "$REQUIRED_ENTRY"; then
    echo "❌ Missing required entry in $OUTPUT_IPA: $REQUIRED_ENTRY" >&2
    exit 1
  fi
done

ls -lh "$OUTPUT_ABS"
echo "✓ Successfully packaged and verified clean unsigned IPA: $OUTPUT_IPA"
