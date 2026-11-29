#!/usr/bin/env bash
# Packages and exhaustively verifies a clean, ad-hoc signed, sideloader-ready iOS .ipa from an .xcarchive.
#
# Key guarantees for Feather / KSign / ESign (zsign), AltStore / SideStore (AltSign), Sideloadly, and TrollStore:
#   1. Flattens/removes code-less SwiftPM resource bundles (e.g. GRDB_GRDB.bundle) after promoting
#      PrivacyInfo.xcprivacy, eliminating nested bundle signature failures (0xe800801c / 0xe8008017) in zsign & installd.
#   2. Generates standalone AppIcon60x60@2x.png / @3x.png / ~ipad.png alongside Assets.car and ensures
#      CFBundleIcons + PkgInfo exist for OTA itms-services:// manifest generation.
#   3. Applies a clean, page-aligned Apple ad-hoc signature (`codesign --force --sign - --timestamp=none`)
#      so the Mach-O binary has a valid LC_CODE_SIGNATURE load command and sealed _CodeSignature/CodeResources.
#   4. Verifies the packaged .ipa against strict PKZIP 2.0 header audit, Info-ZIP `unzip`, macOS `ditto -xk`,
#      live `marmelroy/Zip` v2.1.2 (`Zip.unzipFile`), and post-extraction `codesign --verify --deep --strict`.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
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

echo "Staging $APP_NAME cleanly (stripping resource forks, stale signatures & extended attributes)..."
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

# Step 1: Flatten/remove code-less SwiftPM resource bundles (e.g. GRDB_GRDB.bundle).
# SwiftPM creates GRDB_GRDB.bundle solely to hold PrivacyInfo.xcprivacy, with NO Mach-O executable.
# Nested .bundle directories without CFBundleExecutable cause zsign (Feather/KSign/ESign), AltSign,
# and iOS installd to fail bundle verification during installation.
shopt -s nullglob
for nested_bundle in "$STAGED_APP"/*.bundle; do
  [ -d "$nested_bundle" ] || continue
  nested_plist="$nested_bundle/Info.plist"
  nested_exec=""
  if [ -f "$nested_plist" ] && [ -x /usr/libexec/PlistBuddy ]; then
    nested_exec="$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$nested_plist" 2>/dev/null || true)"
  fi
  if [ -z "$nested_exec" ] || [ ! -f "$nested_bundle/$nested_exec" ]; then
    if [ -f "$nested_bundle/PrivacyInfo.xcprivacy" ] && [ ! -f "$STAGED_APP/PrivacyInfo.xcprivacy" ]; then
      cp "$nested_bundle/PrivacyInfo.xcprivacy" "$STAGED_APP/PrivacyInfo.xcprivacy"
      echo "✓ Promoted PrivacyInfo.xcprivacy from $(basename "$nested_bundle") to root of $APP_NAME"
    fi
    echo "✓ Removed code-less SwiftPM resource bundle: $(basename "$nested_bundle")"
    rm -rf "$nested_bundle"
  fi
done
shopt -u nullglob

# Step 2: Ensure PkgInfo exists (standard 8-byte APPL???? marker expected by iOS installers)
printf 'APPL????' > "$STAGED_APP/PkgInfo"

# Step 3: Verify Info.plist integrity and ensure standalone AppIcon PNGs + CFBundleIcons exist
INFO_PLIST="$STAGED_APP/Info.plist"
if [ ! -f "$INFO_PLIST" ]; then
  echo "❌ Missing Info.plist inside $STAGED_APP" >&2
  exit 1
fi

SRC_ICON="$REPO_ROOT/ios/Auric/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
if [ -f "$SRC_ICON" ] && command -v sips >/dev/null 2>&1; then
  if [ ! -f "$STAGED_APP/AppIcon60x60@2x.png" ]; then
    sips -s format png -z 120 120 "$SRC_ICON" --out "$STAGED_APP/AppIcon60x60@2x.png" >/dev/null
  fi
  if [ ! -f "$STAGED_APP/AppIcon60x60@3x.png" ]; then
    sips -s format png -z 180 180 "$SRC_ICON" --out "$STAGED_APP/AppIcon60x60@3x.png" >/dev/null
  fi
  if [ ! -f "$STAGED_APP/AppIcon76x76@2x~ipad.png" ]; then
    sips -s format png -z 152 152 "$SRC_ICON" --out "$STAGED_APP/AppIcon76x76@2x~ipad.png" >/dev/null
  fi
  echo "✓ Generated standalone AppIcon60x60@2x/3x & AppIcon76x76@2x~ipad PNGs for OTA sideloader manifests"
fi

if [ -x /usr/libexec/PlistBuddy ]; then
  # Ensure CFBundleIcons & CFBundleIcons~ipad contain CFBundleIconFiles and CFBundleIconName
  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons dict" "$INFO_PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons:CFBundlePrimaryIcon dict" "$INFO_PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Delete :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles" "$INFO_PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles array" "$INFO_PLIST"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles:0 string AppIcon60x60" "$INFO_PLIST"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName AppIcon" "$INFO_PLIST" 2>/dev/null || \
    /usr/libexec/PlistBuddy -c "Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName string AppIcon" "$INFO_PLIST"

  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons~ipad dict" "$INFO_PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons~ipad:CFBundlePrimaryIcon dict" "$INFO_PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Delete :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles" "$INFO_PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles array" "$INFO_PLIST"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:0 string AppIcon60x60" "$INFO_PLIST"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:1 string AppIcon76x76" "$INFO_PLIST"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconName AppIcon" "$INFO_PLIST" 2>/dev/null || \
    /usr/libexec/PlistBuddy -c "Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconName string AppIcon" "$INFO_PLIST"
fi

plutil -convert binary1 "$INFO_PLIST"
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
ACTUAL_VERSION="$(read_plist_key CFBundleShortVersionString)"
ACTUAL_BUILD="$(read_plist_key CFBundleVersion)"

echo "Info.plist verified:"
echo "  CFBundleIdentifier         : $ACTUAL_BUNDLE_ID"
echo "  CFBundleExecutable         : $ACTUAL_EXECUTABLE"
echo "  CFBundlePackageType        : $ACTUAL_PKG_TYPE"
echo "  CFBundleShortVersionString : $ACTUAL_VERSION (Build $ACTUAL_BUILD)"
echo "  MinimumOSVersion           : $ACTUAL_MIN_OS"
echo "  DTPlatformName             : $ACTUAL_PLATFORM"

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

# Step 4: Normalize POSIX permissions before ad-hoc code signing
chmod 755 "$STAGE_DIR/Payload"
find "$STAGED_APP" -type d -exec chmod 755 {} +
find "$STAGED_APP" -type f -exec chmod 644 {} +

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
echo "  Binary architectures       : $ARCHS"
if ! printf '%s' "$ARCHS" | grep -q 'arm64'; then
  echo "❌ Main executable does not contain arm64 iOS slice: $ARCHS" >&2
  exit 1
fi

if [ ! -f "$STAGED_APP/Assets.car" ]; then
  echo "❌ Compiled Assets.car missing from $STAGED_APP (AppIcon/AccentColor not compiled)" >&2
  exit 1
fi

# Step 5: Apply a clean ad-hoc code signature (`codesign --force --sign - --timestamp=none`).
# This ensures:
#   - Payload/Auric.app/Auric has a valid, 16KB page-aligned LC_CODE_SIGNATURE load command in __LINKEDIT
#     so zsign (Feather/KSign/ESign), AltSign (AltStore/SideStore), and Sideloadly can re-sign in-place
#     without corrupting Xcode 16/26 ld_prime Mach-O segments.
#   - Payload/Auric.app/_CodeSignature/CodeResources is sealed for TrollStore / direct installation.
if command -v codesign >/dev/null 2>&1; then
  echo "Applying clean ad-hoc code signature to $APP_NAME..."
  if [ -d "$STAGED_APP/Frameworks" ]; then
    while IFS= read -r -d '' fw; do
      codesign --force --sign - --timestamp=none "$fw"
    done < <(find "$STAGED_APP/Frameworks" -maxdepth 2 \( -name '*.framework' -o -name '*.dylib' \) -print0)
  fi
  codesign --force --sign - --timestamp=none "$STAGED_APP"
  if command -v xattr >/dev/null 2>&1; then
    xattr -cr "$STAGED_APP" || true
  fi
  codesign --verify --deep --strict --verbose=2 "$STAGED_APP"
  if [ ! -s "$STAGED_APP/_CodeSignature/CodeResources" ]; then
    echo "❌ _CodeSignature/CodeResources was not created by codesign!" >&2
    exit 1
  fi
  if command -v otool >/dev/null 2>&1; then
    if ! otool -l "$EXEC_PATH" | grep -q 'LC_CODE_SIGNATURE'; then
      echo "❌ Main executable is missing LC_CODE_SIGNATURE load command after codesign!" >&2
      exit 1
    fi
  fi
  echo "✓ Verified clean ad-hoc signature (LC_CODE_SIGNATURE + _CodeSignature/CodeResources)"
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
    if command -v codesign >/dev/null 2>&1; then
      codesign --verify --deep --strict "$test_unzip/Payload/$APP_NAME" || return 1
    fi
    echo "✓ [$strategy_name] Info-ZIP unzip extraction & code signature check passed"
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
    if command -v codesign >/dev/null 2>&1; then
      codesign --verify --deep --strict "$test_ditto/Payload/$APP_NAME" || return 1
    fi
    echo "✓ [$strategy_name] macOS ditto -xk extraction & code signature check passed"
  fi

  # Extractor #3: ACTUAL marmelroy/Zip v2.1.2 Swift library (used by Feather/KSign)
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

if [ -z "$WINNING_STRATEGY" ]; then
  echo "❌ FATAL: No IPA packaging strategy passed all extraction & signature verifiers!" >&2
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
echo "✓ Successfully packaged and verified install-ready IPA with [$WINNING_STRATEGY]: $OUTPUT_IPA"
