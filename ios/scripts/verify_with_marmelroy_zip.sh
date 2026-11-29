#!/usr/bin/env bash
# Compiles and runs the ACTUAL `marmelroy/Zip` (v2.1.2) Swift library + bundled `minizip`
# C engine against a built .ipa file on macOS, then verifies the extracted app bundle's
# Mach-O ad-hoc signature (`codesign --verify --deep --strict`) and bundle structure.

set -euo pipefail

if [ "$#" -lt 2 ]; then
  echo "Usage: $0 <path/to/Auric.ipa> <AppName.app> [ExecutableName]" >&2
  exit 2
fi

IPA_PATH="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
APP_NAME="$2"
EXEC_NAME="${3:-${APP_NAME%.app}}"

if [ ! -f "$IPA_PATH" ]; then
  echo "❌ IPA file not found: $IPA_PATH" >&2
  exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
  echo "⚠️ Swift toolchain not available on this host; skipping live marmelroy/Zip check."
  exit 0
fi

# Bump cache dir version to v2 so the updated harness with codesign + nested-bundle checks compiles fresh
CACHE_DIR="${MARMELROY_ZIP_CACHE_DIR:-/tmp/marmelroy-zip-verifier-v2}"
BIN_PATH="$CACHE_DIR/.build/release/MarmelroyZipCheck"

if [ ! -x "$BIN_PATH" ]; then
  echo "Building marmelroy/Zip v2.1.2 verification harness in $CACHE_DIR..."
  rm -rf "$CACHE_DIR/Sources" "$CACHE_DIR/Package.swift" "$CACHE_DIR/vendor"
  mkdir -p "$CACHE_DIR/Sources/Minizip" "$CACHE_DIR/Sources/Zip" "$CACHE_DIR/Sources/MarmelroyZipCheck" "$CACHE_DIR/vendor"

  git clone --depth 1 --branch 2.1.2 https://github.com/marmelroy/Zip.git "$CACHE_DIR/vendor/Zip"

  cp -R "$CACHE_DIR/vendor/Zip/Zip/minizip/." "$CACHE_DIR/Sources/Minizip/"
  rm -rf "$CACHE_DIR/Sources/Minizip/module" "$CACHE_DIR/Sources/Minizip/iowin32."*
  cp "$CACHE_DIR/vendor/Zip/Zip/"*.swift "$CACHE_DIR/Sources/Zip/"

  PUBLIC_HEADERS_PATH="include"
  if [ ! -d "$CACHE_DIR/Sources/Minizip/include" ]; then
    PUBLIC_HEADERS_PATH="."
  fi

  cat > "$CACHE_DIR/Package.swift" <<EOF
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MarmelroyZipVerifier",
    platforms: [.macOS(.v13)],
    targets: [
        .target(
            name: "Minizip",
            path: "Sources/Minizip",
            publicHeadersPath: "${PUBLIC_HEADERS_PATH}",
            cSettings: [
                .unsafeFlags(["-w"])
            ],
            linkerSettings: [
                .linkedLibrary("z")
            ]
        ),
        .target(
            name: "Zip",
            dependencies: ["Minizip"],
            path: "Sources/Zip"
        ),
        .executableTarget(
            name: "MarmelroyZipCheck",
            dependencies: ["Zip"],
            path: "Sources/MarmelroyZipCheck"
        )
    ]
)
EOF

  cat > "$CACHE_DIR/Sources/MarmelroyZipCheck/main.swift" <<'EOF'
import Foundation
import Zip

guard CommandLine.arguments.count >= 4 else {
    fputs("Usage: MarmelroyZipCheck <ipaPath> <appName> <execName>\n", stderr)
    exit(2)
}

let ipaPath = CommandLine.arguments[1]
let appName = CommandLine.arguments[2]
let execName = CommandLine.arguments[3]

Zip.addCustomFileExtension("ipa")

let fm = FileManager.default
let workDir = fm.temporaryDirectory.appendingPathComponent("marmelroy-verify-\(UUID().uuidString)", isDirectory: true)
defer { try? fm.removeItem(at: workDir) }

func runExtractTest(sourceURL: URL, label: String) throws {
    let destDir = workDir.appendingPathComponent(label, isDirectory: true)
    try fm.createDirectory(at: destDir, withIntermediateDirectories: true)

    var lastProgress = 0.0
    try Zip.unzipFile(sourceURL, destination: destDir, overwrite: true, password: nil, progress: { progress in
        lastProgress = progress
    })

    let appDir = destDir.appendingPathComponent("Payload").appendingPathComponent(appName)
    let required = ["Info.plist", execName, "Assets.car", "_CodeSignature/CodeResources"]
    for rel in required {
        let p = appDir.appendingPathComponent(rel)
        guard fm.fileExists(atPath: p.path),
              let attrs = try? fm.attributesOfItem(atPath: p.path),
              let size = attrs[.size] as? NSNumber,
              size.int64Value > 0 else {
            fputs("❌ marmelroy/Zip (\(label)) extracted archive missing or empty: Payload/\(appName)/\(rel)\n", stderr)
            exit(1)
        }
    }

    // Ensure no nested .bundle directories remain inside Payload/App.app
    if let items = try? fm.contentsOfDirectory(atPath: appDir.path) {
        for item in items where item.hasSuffix(".bundle") {
            fputs("❌ marmelroy/Zip (\(label)) found forbidden nested resource bundle: Payload/\(appName)/\(item)\n", stderr)
            exit(1)
        }
    }

    let execPath = appDir.appendingPathComponent(execName).path
    guard fm.isExecutableFile(atPath: execPath) else {
        fputs("❌ marmelroy/Zip (\(label)) did not preserve executable bit on Payload/\(appName)/\(execName)\n", stderr)
        exit(1)
    }

    // Verify with macOS codesign that the extracted bundle seal & Mach-O signature are 100% intact
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    proc.arguments = ["--verify", "--deep", "--strict", appDir.path]
    try proc.run()
    proc.waitUntilExit()
    guard proc.terminationStatus == 0 else {
        fputs("❌ marmelroy/Zip (\(label)) extracted app failed codesign --verify --deep --strict (status \(proc.terminationStatus))\n", stderr)
        exit(1)
    }

    print("✓ marmelroy/Zip (\(label)) extracted cleanly & passed codesign verification (progress=\(String(format: "%.0f%%", lastProgress * 100)))")
}

do {
    try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
    let directURL = URL(fileURLWithPath: ipaPath)
    try runExtractTest(sourceURL: directURL, label: "direct")

    let spacedCopy = workDir.appendingPathComponent("Auric 2.ipa")
    try fm.copyItem(at: directURL, to: spacedCopy)
    try runExtractTest(sourceURL: spacedCopy, label: "spaced-filename")
} catch let zipErr as ZipError {
    fputs("❌ marmelroy/Zip FAILED with Zip.ZipError: \(zipErr) (\(zipErr.localizedDescription))\n", stderr)
    exit(1)
} catch {
    fputs("❌ marmelroy/Zip FAILED with error: \(error)\n", stderr)
    exit(1)
}
EOF

  (cd "$CACHE_DIR" && swift build -c release)
fi

echo "Running live marmelroy/Zip v2.1.2 extraction & codesign verification on $IPA_PATH..."
"$BIN_PATH" "$IPA_PATH" "$APP_NAME" "$EXEC_NAME"
