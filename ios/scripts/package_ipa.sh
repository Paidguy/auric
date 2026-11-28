#!/usr/bin/env bash
# Packages and exhaustively verifies a clean, unsigned iOS .ipa from an .xcarchive.
# Tests candidate packaging strategies in priority order against:
#   1. Info-ZIP `unzip -tq` + full extraction check
#   2. macOS `ditto -xk` extraction check (when on macOS)
#   3. Live `marmelroy/Zip` v2.1.2 (`Zip.unzipFile`) extraction test on macOS CI
#      (the EXACT library used by Feather/KSign that throws `Zip.ZipError error 1`)
#
# Refuses to succeed unless the produced .ipa passes EVERY available extractor.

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

if [ -d "$STAGED_APP/Frameworks" ]; then
  find "$STAGED_APP/Frameworks" -type f \( -name '*.dylib' -o -perm -u+x \) -exec chmod 755 {} +
fi

ARCHS="$(lipo -archs "$EXEC_PATH" 2>/dev/null || file "$EXEC_PATH")"
echo "  Binary architectures: $ARCHS"
if ! printf '%s' "$ARCHS" | grep -q 'arm64'; then
  echo "❌ Main executable does not contain arm64 iOS slice: $ARCHS" >&2
  exit 1
fi

if [ ! -f "$STAGED_APP/Assets.car" ]; then
  echo "❌ Compiled Assets.car missing from $STAGED_APP (AppIcon/AccentColor not compiled)" >&2
  exit 1
fi

OUTPUT_DIR="$(cd "$(dirname "$OUTPUT_IPA")" && pwd)"
OUTPUT_ABS="$OUTPUT_DIR/$(basename "$OUTPUT_IPA")"
rm -f "$OUTPUT_ABS" "${OUTPUT_ABS}.sha256"

verify_candidate() {
  local candidate_ipa="$1"
  local strategy_name="$2"
  local strict_audit="$3"

  if [ "$strict_audit" = "1" ]; then
    if ! python3 "$SCRIPT_DIR/build_clean_ipa.py" --audit-only "$candidate_ipa" "$APP_NAME" "$ACTUAL_EXECUTABLE"; then
      echo "⚠️ [$strategy_name] failed strict PKZIP 2.0 audit" >&2
      return 1
    fi
  fi

  # Extractor #1: Info-ZIP `unzip`
  if command -v unzip >/dev/null 2>&1; then
    local test_unzip="$STAGE_DIR/test-unzip-$strategy_name"
    rm -rf "$test_unzip"
    mkdir -p "$test_unzip"
    if ! unzip -tq "$candidate_ipa" || ! unzip -q "$candidate_ipa" -d "$test_unzip"; then
      echo "⚠️ [$strategy_name] failed Info-ZIP unzip extraction" >&2
      return 1
    fi
    test -s "$test_unzip/Payload/$APP_NAME/Info.plist" || return 1
    test -s "$test_unzip/Payload/$APP_NAME/$ACTUAL_EXECUTABLE" || return 1
    test -s "$test_unzip/Payload/$APP_NAME/Assets.car" || return 1
    echo "✓ [$strategy_name] Info-ZIP unzip extraction passed"
  fi

  # Extractor #2: macOS Archive Utility (`ditto -xk`)
  if command -v ditto >/dev/null 2>&1; then
    local test_ditto="$STAGE_DIR/test-ditto-$strategy_name"
    rm -rf "$test_ditto"
    mkdir -p "$test_ditto"
    if ! ditto -xk "$candidate_ipa" "$test_ditto"; then
      echo "⚠️ [$strategy_name] failed macOS ditto -xk extraction" >&2
      return 1
    fi
    test -s "$test_ditto/Payload/$APP_NAME/Info.plist" || return 1
    test -s "$test_ditto/Payload/$APP_NAME/$ACTUAL_EXECUTABLE" || return 1
    test -s "$test_ditto/Payload/$APP_NAME/Assets.car" || return 1
    echo "✓ [$strategy_name] macOS ditto -xk extraction passed"
  fi

  # Extractor #3: ACTUAL marmelroy/Zip v2.1.2 Swift library (the exact library behind Zip.ZipError 1)
  if [ "${VERIFY_MARMELROY_ZIP:-1}" = "1" ] && [ -x "$SCRIPT_DIR/verify_with_marmelroy_zip.sh" ] && command -v swift >/dev/null 2>&1; then
    if ! "$SCRIPT_DIR/verify_with_marmelroy_zip.sh" "$candidate_ipa" "$APP_NAME" "$ACTUAL_EXECUTABLE"; then
      echo "⚠️ [$strategy_name] FAILED live marmelroy/Zip v2.1.2 extraction!" >&2
      return 1
    fi
  fi

  return 0
}

WINNING_STRATEGY=""

# Strategy 1: Native Info-ZIP strict PKZIP 2.0 (-X strips all extra fields, DEFLATE level 6)
if [ -z "$WINNING_STRATEGY" ] && command -v zip >/dev/null 2>&1; then
  echo "Trying strategy 1: native Info-ZIP (zip -qr -X -6)..."
  rm -f "$OUTPUT_ABS"
  (cd "$STAGE_DIR" && COPYFILE_DISABLE=1 zip -qr -X -6 "$OUTPUT_ABS" Payload)
  if verify_candidate "$OUTPUT_ABS" "native-zip-no-extra" "1"; then
    WINNING_STRATEGY="native-zip-no-extra"
  fi
fi

# Strategy 2: Deterministic Python PKZIP 2.0 (zero data descriptors, zero extra fields)
if [ -z "$WINNING_STRATEGY" ]; then
  echo "Trying strategy 2: deterministic Python PKZIP 2.0..."
  rm -f "$OUTPUT_ABS"
  python3 "$SCRIPT_DIR/build_clean_ipa.py" "$STAGED_APP" "$OUTPUT_ABS" "$ACTUAL_EXECUTABLE"
  if verify_candidate "$OUTPUT_ABS" "python-pkzip20" "1"; then
    WINNING_STRATEGY="python-pkzip20"
  fi
fi

# Strategy 3: Native Info-ZIP standard headers (zip -qr -6 without -X)
if [ -z "$WINNING_STRATEGY" ] && command -v zip >/dev/null 2>&1; then
  echo "Trying strategy 3: native Info-ZIP standard (zip -qr -6)..."
  rm -f "$OUTPUT_ABS"
  (cd "$STAGE_DIR" && COPYFILE_DISABLE=1 zip -qr -6 "$OUTPUT_ABS" Payload)
  if verify_candidate "$OUTPUT_ABS" "native-zip-standard" "0"; then
    WINNING_STRATEGY="native-zip-standard"
  fi
fi

# Strategy 4: Native Info-ZIP uncompressed STORED (zip -qr -X -0 — zero zlib inflate needed)
if [ -z "$WINNING_STRATEGY" ] && command -v zip >/dev/null 2>&1; then
  echo "Trying strategy 4: native Info-ZIP STORED uncompressed (zip -qr -X -0)..."
  rm -f "$OUTPUT_ABS"
  (cd "$STAGE_DIR" && COPYFILE_DISABLE=1 zip -qr -X -0 "$OUTPUT_ABS" Payload)
  if verify_candidate "$OUTPUT_ABS" "native-zip-stored" "1"; then
    WINNING_STRATEGY="native-zip-stored"
  fi
fi

if [ -z "$WINNING_STRATEGY" ]; then
  echo "❌ FATAL: No IPA packaging strategy passed all extraction verifiers (including marmelroy/Zip)!" >&2
  exit 1
fi

echo "✓ Winning verified IPA strategy: $WINNING_STRATEGY"

if command -v zipinfo >/dev/null 2>&1; then
  zipinfo -h "$OUTPUT_ABS"
  echo "--- Archive Entries ---"
  zipinfo -1 "$OUTPUT_ABS" | head -n 40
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
echo "✓ Successfully packaged and verified IPA with [$WINNING_STRATEGY]: $OUTPUT_IPA"
