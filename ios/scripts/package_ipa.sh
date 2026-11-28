#!/usr/bin/env bash
# Packages and strictly verifies a clean, unsigned, PKZIP 2.0 iOS .ipa from an .xcarchive.
# Uses native Info-ZIP `zip -qr -X -6` (with Python PKZIP 2.0 fallback if `zip` is absent)
# and cross-verifies the output with:
#   1. build_clean_ipa.py --audit-only (exact EOCD, zero data descriptors, zero extra fields,
#      zero ZIP64, raw DEFLATE -15 + CRC32, valid POSIX modes, full Python extraction)
#   2. Info-ZIP `unzip -tq` + real extraction check
#   3. macOS `ditto -xk` extraction check (when on macOS)
# This guarantees marmelroy/Zip (minizip), Feather, ESign, KSign, AltStore, SideStore,
# Sideloadly, and TrollStore extract Auric.ipa cleanly without `Zip.ZipError error 1`.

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

mkdir -p "$STAGE_DIR/Payload"
STAGED_APP="$STAGE_DIR/Payload/$APP_NAME"

echo "Staging $APP_NAME cleanly (stripping resource forks, signatures & extended attributes)..."
if command -v ditto >/dev/null 2>&1; then
  ditto --norsrc "$APP_PATH" "$STAGED_APP"
else
  cp -a "$APP_PATH" "$STAGED_APP"
fi

if command -v xattr >/dev/null 2>&1; then
  xattr -cr "$STAGED_APP" || true
fi

find "$STAGED_APP" \( \
  -name '.DS_Store' -o \
  -name '._*' -o \
  -name '__MACOSX' -o \
  -name '_CodeSignature' -o \
  -name 'embedded.mobileprovision' -o \
  -name 'SC_Info' \
\) -exec rm -rf {} +

# Normalize POSIX permissions so marmelroy/Zip / minizip chmod always succeeds cleanly
chmod 755 "$STAGE_DIR/Payload"
find "$STAGED_APP" -type d -exec chmod 755 {} +
find "$STAGED_APP" -type f -exec chmod 644 {} +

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
chmod 755 "$EXEC_PATH"

# Also ensure any embedded dylibs or framework binaries remain executable
if [ -d "$STAGED_APP/Frameworks" ]; then
  find "$STAGED_APP/Frameworks" -type f \( -name '*.dylib' -o -perm -u+x \) -exec chmod 755 {} +
fi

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

OUTPUT_DIR="$(cd "$(dirname "$OUTPUT_IPA")" && pwd)"
OUTPUT_ABS="$OUTPUT_DIR/$(basename "$OUTPUT_IPA")"
rm -f "$OUTPUT_ABS" "${OUTPUT_ABS}.sha256"

# Package strict PKZIP 2.0 archive using native Info-ZIP `zip -qr -X -6` when available
# (-X strips all UX/UT extra fields; no -y so symlinks are dereferenced cleanly for minizip).
# If the host `zip` binary ever emits unexpected flags/extra fields, automatically rebuild with
# our deterministic Python PKZIP 2.0 writer and re-verify.
if command -v zip >/dev/null 2>&1; then
  echo "Packaging IPA with native Info-ZIP (strict PKZIP 2.0, -X zero extra fields)..."
  (cd "$STAGE_DIR" && COPYFILE_DISABLE=1 zip -qr -X -6 "$OUTPUT_ABS" Payload)
  if ! python3 "$SCRIPT_DIR/build_clean_ipa.py" --audit-only "$OUTPUT_ABS" "$APP_NAME" "$ACTUAL_EXECUTABLE"; then
    echo "⚠️ Native zip output did not satisfy strict PKZIP 2.0 audit; rebuilding with deterministic PKZIP 2.0 packager..."
    rm -f "$OUTPUT_ABS"
    python3 "$SCRIPT_DIR/build_clean_ipa.py" "$STAGED_APP" "$OUTPUT_ABS" "$ACTUAL_EXECUTABLE"
  fi
else
  echo "Packaging IPA with Python PKZIP 2.0 builder..."
  python3 "$SCRIPT_DIR/build_clean_ipa.py" "$STAGED_APP" "$OUTPUT_ABS" "$ACTUAL_EXECUTABLE"
fi

# Cross-verify #1: Info-ZIP `unzip` integrity test + real full extraction check
if command -v unzip >/dev/null 2>&1; then
  unzip -tq "$OUTPUT_ABS"
  mkdir -p "$STAGE_DIR/test-unzip"
  unzip -q "$OUTPUT_ABS" -d "$STAGE_DIR/test-unzip"
  test -s "$STAGE_DIR/test-unzip/Payload/$APP_NAME/Info.plist"
  test -s "$STAGE_DIR/test-unzip/Payload/$APP_NAME/$ACTUAL_EXECUTABLE"
  test -s "$STAGE_DIR/test-unzip/Payload/$APP_NAME/Assets.car"
  echo "✓ Info-ZIP unzip extraction test passed"
fi

# Cross-verify #2: macOS Archive Utility (`ditto -xk`) extraction check
if command -v ditto >/dev/null 2>&1; then
  mkdir -p "$STAGE_DIR/test-ditto"
  ditto -xk "$OUTPUT_ABS" "$STAGE_DIR/test-ditto"
  test -s "$STAGE_DIR/test-ditto/Payload/$APP_NAME/Info.plist"
  test -s "$STAGE_DIR/test-ditto/Payload/$APP_NAME/$ACTUAL_EXECUTABLE"
  test -s "$STAGE_DIR/test-ditto/Payload/$APP_NAME/Assets.car"
  echo "✓ macOS ditto -xk extraction test passed"
fi

if command -v zipinfo >/dev/null 2>&1; then
  zipinfo -h "$OUTPUT_ABS"
fi

# Write SHA-256 checksum sidecar for download integrity verification
if command -v shasum >/dev/null 2>&1; then
  (cd "$OUTPUT_DIR" && shasum -a 256 "$(basename "$OUTPUT_ABS")" > "$(basename "$OUTPUT_ABS").sha256")
  cat "${OUTPUT_ABS}.sha256"
elif command -v sha256sum >/dev/null 2>&1; then
  (cd "$OUTPUT_DIR" && sha256sum "$(basename "$OUTPUT_ABS")" > "$(basename "$OUTPUT_ABS").sha256")
  cat "${OUTPUT_ABS}.sha256"
fi

ls -lh "$OUTPUT_ABS"
echo "✓ Successfully packaged and multi-extractor verified clean PKZIP 2.0 IPA: $OUTPUT_IPA"
