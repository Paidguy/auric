#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Auric Playback Queue & Fisher-Yates Shuffle Unit Test Runner
# Compiles the production PlaybackQueueController.swift and PlaybackQueueTests.swift
# directly with swiftc and executes the entire test suite deterministically.
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "::notice::swiftc not available on this host; skipping native Swift test execution."
  exit 0
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

# Create lightweight test harness shim providing RepeatMode, TrackRecord,
# MetadataOverrideRecord, EffectiveTrack, and a standalone XCTest runner
# so PlaybackQueueController.swift and PlaybackQueueTests.swift compile and run
# natively without requiring a booted iOS Simulator or GRDB binary link.
cat << 'EOF' > "${WORK_DIR}/TestHarness.swift"
import Foundation

enum RepeatMode: String, Codable, CaseIterable, Sendable {
    case off
    case all
    case one
}

struct TrackRecord: Codable, Identifiable, Hashable, Sendable {
    var id: Int64?
    var folderId: Int64?
    var relativePath: String
    var absolutePathBookmarkHint: String
    var fileName: String
    var fileSize: Int64
    var modifiedAt: TimeInterval
    var title: String
    var sortTitle: String
    var artist: String
    var sortArtist: String
    var albumArtist: String
    var sortAlbumArtist: String
    var album: String
    var sortAlbum: String
    var albumId: Int64?
    var artistId: Int64?
    var trackNumber: Int?
    var trackTotal: Int?
    var discNumber: Int?
    var discTotal: Int?
    var year: Int?
    var genre: String?
    var composer: String?
    var comment: String?
    var isCompilation: Bool
    var replayGainTrackDb: Double?
    var replayGainAlbumDb: Double?
    var musicBrainzTrackId: String?
    var musicBrainzAlbumId: String?
    var musicBrainzArtistId: String?
    var duration: Double
    var codec: String
    var bitDepth: Int?
    var sampleRate: Int
    var channels: Int
    var bitrateKbps: Int?
    var isLossless: Bool
    var isHiRes: Bool
    var isSupported: Bool
    var unsupportedReason: String?
    var artworkKey: String?
    var embeddedLyrics: String?
    var dateAdded: Date
    var lastPlayedAt: Date?
    var playCount: Int
    var contentHash: String? = nil
    var isAvailable: Bool = true
    var bookmarkData: Data? = nil
    var qualityBadge: String { codec }
}

struct MetadataOverrideRecord: Codable, Identifiable, Hashable, Sendable {
    var trackId: Int64
    var title: String?
    var artist: String?
    var albumArtist: String?
    var album: String?
    var trackNumber: Int?
    var discNumber: Int?
    var year: Int?
    var genre: String?
    var composer: String?
    var comment: String?
    var customArtworkKey: String?
    var updatedAt: Date = Date()
    var id: Int64 { trackId }
}

struct EffectiveTrack: Identifiable, Hashable, Sendable {
    let raw: TrackRecord
    let overrideRecord: MetadataOverrideRecord?
    var isFavorite: Bool

    var id: Int64 { raw.id ?? 0 }
    var title: String { overrideRecord?.title ?? raw.title }
    var artist: String { overrideRecord?.artist ?? raw.artist }
    var albumArtist: String { overrideRecord?.albumArtist ?? raw.albumArtist }
    var album: String { overrideRecord?.album ?? raw.album }
    var trackNumber: Int? { overrideRecord?.trackNumber ?? raw.trackNumber }
    var discNumber: Int? { overrideRecord?.discNumber ?? raw.discNumber }
    var year: Int? { overrideRecord?.year ?? raw.year }
    var genre: String? { overrideRecord?.genre ?? raw.genre }
    var composer: String? { overrideRecord?.composer ?? raw.composer }
    var comment: String? { overrideRecord?.comment ?? raw.comment }
    var artworkKey: String? { overrideRecord?.customArtworkKey ?? raw.artworkKey }
    var duration: Double { raw.duration }
    var codec: String { raw.codec }
    var bitDepth: Int? { raw.bitDepth }
    var sampleRate: Int { raw.sampleRate }
    var channels: Int { raw.channels }
    var bitrateKbps: Int? { raw.bitrateKbps }
    var isLossless: Bool { raw.isLossless }
    var isHiRes: Bool { raw.isHiRes }
    var isSupported: Bool { raw.isSupported }
    var unsupportedReason: String? { raw.unsupportedReason }
    var qualityBadge: String { raw.qualityBadge }
    var replayGainTrackDb: Double? { raw.replayGainTrackDb }
    var replayGainAlbumDb: Double? { raw.replayGainAlbumDb }
    var isAvailable: Bool { raw.isAvailable }
    var contentHash: String? { raw.contentHash }
}

class XCTestCase {
    required init() {}
}

private var failureCount = 0

func XCTAssertEqual<T: Equatable>(_ a: @autoclosure () -> T, _ b: @autoclosure () -> T, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    let lhs = a()
    let rhs = b()
    if lhs != rhs {
        failureCount += 1
        print("❌ XCTAssertEqual failed at \(file):\(line) — (\(lhs)) != (\(rhs)) \(message)")
    }
}

func XCTAssertNotEqual<T: Equatable>(_ a: @autoclosure () -> T, _ b: @autoclosure () -> T, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    let lhs = a()
    let rhs = b()
    if lhs == rhs {
        failureCount += 1
        print("❌ XCTAssertNotEqual failed at \(file):\(line) — (\(lhs)) == (\(rhs)) \(message)")
    }
}

func XCTAssertTrue(_ expr: @autoclosure () -> Bool, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    if !expr() {
        failureCount += 1
        print("❌ XCTAssertTrue failed at \(file):\(line) \(message)")
    }
}

func XCTAssertFalse(_ expr: @autoclosure () -> Bool, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    if expr() {
        failureCount += 1
        print("❌ XCTAssertFalse failed at \(file):\(line) \(message)")
    }
}

func XCTAssertNil<T>(_ expr: @autoclosure () -> T?, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    if let val = expr() {
        failureCount += 1
        print("❌ XCTAssertNil failed at \(file):\(line) — got \(val) \(message)")
    }
}

func XCTAssertGreaterThan<T: Comparable>(_ a: @autoclosure () -> T, _ b: @autoclosure () -> T, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    let lhs = a()
    let rhs = b()
    if !(lhs > rhs) {
        failureCount += 1
        print("❌ XCTAssertGreaterThan failed at \(file):\(line) — !(\(lhs) > \(rhs)) \(message)")
    }
}

func XCTAssertLessThan<T: Comparable>(_ a: @autoclosure () -> T, _ b: @autoclosure () -> T, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    let lhs = a()
    let rhs = b()
    if !(lhs < rhs) {
        failureCount += 1
        print("❌ XCTAssertLessThan failed at \(file):\(line) — !(\(lhs) < \(rhs)) \(message)")
    }
}

func XCTFail(_ message: String = "", file: StaticString = #file, line: UInt = #line) {
    failureCount += 1
    print("❌ XCTFail at \(file):\(line) — \(message)")
}
EOF

# Strip 'import XCTest' and '@testable import Auric' from PlaybackQueueTests.swift for standalone compilation
sed -E '/^(import XCTest|@testable import Auric)$/d' "${IOS_DIR}/AuricTests/PlaybackQueueTests.swift" > "${WORK_DIR}/PlaybackQueueTests_Standalone.swift"

# Auto-discover all test*() methods in PlaybackQueueTests.swift and generate main.swift
cat << 'EOF' > "${WORK_DIR}/main.swift"
import Foundation

let suite = PlaybackQueueTests()
var executed = 0

func runTest(_ name: String, _ block: () -> Void) {
    let before = failureCount
    block()
    executed += 1
    if failureCount == before {
        print("  ✓ \(name)")
    }
}

print("=== Running Auric PlaybackQueue & Fisher-Yates Shuffle Unit Tests ===")
EOF

grep -oE 'func test[A-Za-z0-9_]+\(\)' "${IOS_DIR}/AuricTests/PlaybackQueueTests.swift" | sed -E 's/func (test[A-Za-z0-9_]+)\(\)/runTest("\1") { suite.\1() }/' >> "${WORK_DIR}/main.swift"

cat << 'EOF' >> "${WORK_DIR}/main.swift"
if failureCount > 0 {
    print("❌ \(failureCount) assertion(s) failed across \(executed) unit tests.")
    exit(1)
} else {
    print("✅ All \(executed) PlaybackQueue & Fisher-Yates Shuffle unit tests passed.")
}
EOF

swiftc \
  "${WORK_DIR}/TestHarness.swift" \
  "${IOS_DIR}/Auric/Audio/PlaybackQueueController.swift" \
  "${WORK_DIR}/PlaybackQueueTests_Standalone.swift" \
  "${WORK_DIR}/main.swift" \
  -o "${WORK_DIR}/auric_playback_tests"

"${WORK_DIR}/auric_playback_tests"
