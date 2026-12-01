import Foundation
import XCTest
@testable import Auric

final class PlaybackQueueTests: XCTestCase {

    // MARK: - Test Track Factory

    private func makeTrack(
        id: Int64,
        title: String? = nil,
        artist: String = "Auric Test Artist",
        album: String = "Auric Test Album",
        trackNumber: Int? = nil,
        discNumber: Int? = 1,
        isSupported: Bool = true,
        isAvailable: Bool = true,
        isFavorite: Bool = false
    ) -> EffectiveTrack {
        let resolvedTitle = title ?? "Track \(id)"
        let raw = TrackRecord(
            id: id,
            folderId: 1,
            relativePath: "Album/\(resolvedTitle).flac",
            absolutePathBookmarkHint: "/Documents/Album/\(resolvedTitle).flac",
            fileName: "\(resolvedTitle).flac",
            fileSize: 24_000_000,
            modifiedAt: 1_700_000_000,
            title: resolvedTitle,
            sortTitle: resolvedTitle,
            artist: artist,
            sortArtist: artist,
            albumArtist: artist,
            sortAlbumArtist: artist,
            album: album,
            sortAlbum: album,
            albumId: 10,
            artistId: 20,
            trackNumber: trackNumber ?? Int(id),
            trackTotal: 10,
            discNumber: discNumber,
            discTotal: 1,
            year: 2026,
            genre: "Electronic",
            composer: nil,
            comment: nil,
            isCompilation: false,
            replayGainTrackDb: -1.5,
            replayGainAlbumDb: -2.0,
            musicBrainzTrackId: nil,
            musicBrainzAlbumId: nil,
            musicBrainzArtistId: nil,
            duration: 210.0,
            codec: "FLAC",
            bitDepth: 24,
            sampleRate: 96_000,
            channels: 2,
            bitrateKbps: 2800,
            isLossless: true,
            isHiRes: true,
            isSupported: isSupported,
            unsupportedReason: isSupported ? nil : "Unsupported codec",
            artworkKey: "art_\(id)",
            embeddedLyrics: nil,
            dateAdded: Date(timeIntervalSince1970: 1_700_000_000),
            lastPlayedAt: nil,
            playCount: 0,
            contentHash: "hash_\(id)",
            isAvailable: isAvailable,
            bookmarkData: nil
        )
        return EffectiveTrack(raw: raw, overrideRecord: nil, isFavorite: isFavorite)
    }

    private func makeTracks(ids: [Int64]) -> [EffectiveTrack] {
        ids.enumerated().map { offset, id in
            makeTrack(id: id, trackNumber: offset + 1)
        }
    }

    // MARK: - 1. Queue Loading & Single Source of Truth

    func testPlayLoadsUnshuffledQueueAndSelectsAnchorTrack() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3, 4, 5])

        let current = controller.play(track: tracks[2], inQueue: tracks)
        XCTAssertEqual(current?.id, 3)
        XCTAssertEqual(controller.currentIndex, 2)
        XCTAssertEqual(controller.tracks.map(\.id), [1, 2, 3, 4, 5])
        XCTAssertEqual(controller.unshuffledTracks.map(\.id), [1, 2, 3, 4, 5])
        XCTAssertEqual(controller.upcomingTracks.map(\.id), [4, 5])
    }

    // MARK: - 2. Play Next & Add to Queue Insertion

    func testPlayNextInsertsImmediatelyAfterCurrentTrack() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3, 4])
        controller.play(track: tracks[1], inQueue: tracks) // Playing track 2 at index 1

        let bonusTrack = makeTrack(id: 99, title: "Bonus Song")
        let outcome = controller.playNext(bonusTrack)

        XCTAssertEqual(outcome, .updatedQueue(nextTrackChanged: true))
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentTrack?.id, 2)
        XCTAssertEqual(controller.tracks.map(\.id), [1, 2, 99, 3, 4])
        XCTAssertEqual(controller.upcomingTracks.map(\.id), [99, 3, 4])
    }

    func testPlayNextOnEmptyQueueStartsQueueImmediately() {
        var controller = PlaybackQueueController()
        let track = makeTrack(id: 42)

        let outcome = controller.playNext(track)
        XCTAssertEqual(outcome, .startedNewQueue(track))
        XCTAssertEqual(controller.count, 1)
        XCTAssertEqual(controller.currentIndex, 0)
        XCTAssertEqual(controller.currentTrack?.id, 42)
    }

    func testMultiplePlayNextInsertionsFollowLIFOImmediateOrder() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3])
        controller.play(track: tracks[0], inQueue: tracks)

        controller.playNext(makeTrack(id: 10))
        controller.playNext(makeTrack(id: 20))

        // Most recent "Play Next" track (20) must play immediately next, followed by 10, then 2, 3
        XCTAssertEqual(controller.tracks.map(\.id), [1, 20, 10, 2, 3])
        XCTAssertEqual(controller.currentIndex, 0)
    }

    func testAddToQueueAppendsToEndOfQueue() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3])
        controller.play(track: tracks[0], inQueue: tracks)

        let appendedFirst = makeTrack(id: 50)
        let appendedSecond = makeTrack(id: 60)

        let out1 = controller.addToQueue(appendedFirst)
        let out2 = controller.addToQueue(appendedSecond)

        XCTAssertEqual(out1, .updatedQueue(nextTrackChanged: false))
        XCTAssertEqual(out2, .updatedQueue(nextTrackChanged: false))
        XCTAssertEqual(controller.tracks.map(\.id), [1, 2, 3, 50, 60])
        XCTAssertEqual(controller.currentIndex, 0)
    }

    func testAddToQueueWhenOnLastTrackSignalsNextTrackChanged() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2])
        controller.play(track: tracks[1], inQueue: tracks) // At index 1 (last track)

        let outcome = controller.addToQueue(makeTrack(id: 3))
        XCTAssertEqual(outcome, .updatedQueue(nextTrackChanged: true))
        XCTAssertEqual(controller.peekNextScheduledIndex(), 2)
    }

    func testAddToQueueOnEmptyQueueStartsQueueImmediately() {
        var controller = PlaybackQueueController()
        let track = makeTrack(id: 77)

        let outcome = controller.addToQueue(track)
        XCTAssertEqual(outcome, .startedNewQueue(track))
        XCTAssertEqual(controller.tracks.map(\.id), [77])
        XCTAssertEqual(controller.currentIndex, 0)
    }

    // MARK: - 3. Removal & Clear Up Next

    func testRemoveUpcomingTrackPreservesCurrentTrackAndIndex() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3, 4])
        controller.play(track: tracks[1], inQueue: tracks) // Current = track 2 at index 1

        let outcome = controller.removeFromQueue(at: IndexSet(integer: 2)) // Remove track 3 (immediate next)
        XCTAssertEqual(outcome, .nonCurrentTrackRemoved(nextTrackChanged: true))
        XCTAssertEqual(controller.tracks.map(\.id), [1, 2, 4])
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentTrack?.id, 2)
    }

    func testRemovePreviousTrackUpdatesCurrentIndexWithoutInterruptingCurrentTrack() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3, 4])
        controller.play(track: tracks[2], inQueue: tracks) // Current = track 3 at index 2

        let outcome = controller.removeFromQueue(at: IndexSet(integer: 0)) // Remove track 1 before current
        XCTAssertEqual(outcome, .nonCurrentTrackRemoved(nextTrackChanged: false))
        XCTAssertEqual(controller.tracks.map(\.id), [2, 3, 4])
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentTrack?.id, 3)
    }

    func testRemoveCurrentTrackAdvancesToNextSlotOrClampsToEnd() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3])
        controller.play(track: tracks[1], inQueue: tracks) // Current = track 2 at index 1

        let outcome = controller.removeFromQueue(at: IndexSet(integer: 1))
        XCTAssertEqual(outcome, .currentTrackRemoved(newIndex: 1, newTrack: tracks[2]))
        XCTAssertEqual(controller.tracks.map(\.id), [1, 3])
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentTrack?.id, 3)
    }

    func testRemoveAllTracksEmptiesQueueGracefully() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2])
        controller.play(track: tracks[0], inQueue: tracks)

        let outcome = controller.removeFromQueue(at: IndexSet([0, 1]))
        XCTAssertEqual(outcome, .queueEmptied)
        XCTAssertTrue(controller.isEmpty)
        XCTAssertNil(controller.currentTrack)
    }

    func testClearUpNextKeepsOnlyCurrentTrackAtIndexZero() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3, 4])
        controller.play(track: tracks[2], inQueue: tracks) // Track 3 at index 2

        let didClear = controller.clearUpNext()
        XCTAssertTrue(didClear)
        XCTAssertEqual(controller.tracks.map(\.id), [3])
        XCTAssertEqual(controller.currentIndex, 0)
        XCTAssertEqual(controller.currentTrack?.id, 3)
    }

    // MARK: - 4. Drag-and-Drop Reordering & Duplicate Track Safety

    func testDragAndDropReorderingUpdatesPlaybackOrderAndPreservesCurrentTrack() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3, 4, 5])
        controller.play(track: tracks[1], inQueue: tracks) // Track 2 at index 1

        // Move track 5 (index 4) to immediately after current track (index 2)
        let outcome = controller.moveQueueItem(from: IndexSet(integer: 4), to: 2)
        XCTAssertEqual(outcome, .updatedQueue(nextTrackChanged: true))
        XCTAssertEqual(controller.tracks.map(\.id), [1, 2, 5, 3, 4])
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentTrack?.id, 2)

        // Move track 4 (now index 4) before current track (index 0)
        _ = controller.moveQueueItem(from: IndexSet(integer: 4), to: 0)
        XCTAssertEqual(controller.tracks.map(\.id), [4, 1, 2, 5, 3])
        XCTAssertEqual(controller.currentIndex, 2)
        XCTAssertEqual(controller.currentTrack?.id, 2)
    }

    func testDuplicateTracksInQueueReorderingAndRemovalMaintainExactActiveInstance() {
        var controller = PlaybackQueueController()
        let t1 = makeTrack(id: 1)
        let t2 = makeTrack(id: 2)
        controller.play(track: t1, inQueue: [t1, t2])
        // Queue duplicate instance of t1 via Play Next and another at the end
        controller.playNext(t1)
        controller.addToQueue(t1)
        // Queue is now: [t1(active, idx 0), t1(dup1, idx 1), t2(idx 2), t1(dup2, idx 3)]
        XCTAssertEqual(controller.tracks.map(\.id), [1, 1, 2, 1])

        let activeEntryId = controller.currentEntry?.entryId
        let dup1EntryId = controller.entries[1].entryId
        let dup2EntryId = controller.entries[3].entryId
        XCTAssertNotEqual(activeEntryId, dup1EntryId)
        XCTAssertNotEqual(dup1EntryId, dup2EntryId)

        // Play the second copy of t1 (at index 1)
        controller.playEntry(at: 1)
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentEntry?.entryId, dup1EntryId)

        // Move the third copy of t1 (index 3) to index 0 (before the playing copy)
        controller.moveQueueItem(from: IndexSet(integer: 3), to: 0)
        // Expected order of entryIds: [dup2, active, dup1(current!), t2]
        XCTAssertEqual(controller.currentIndex, 2, "currentIndex must follow dup1EntryId, not snap to index 0")
        XCTAssertEqual(controller.currentEntry?.entryId, dup1EntryId)

        // Remove the first copy at index 0
        controller.removeFromQueue(at: IndexSet(integer: 0))
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentEntry?.entryId, dup1EntryId)
    }

    // MARK: - 5. Previous & Next Transport Navigation Across Repeat Modes

    func testNextAndPreviousNavigationWithRepeatOff() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3])
        controller.repeatMode = .off
        controller.play(track: tracks[0], inQueue: tracks)

        // Previous at index 0 with Repeat Off restarts current track
        XCTAssertEqual(controller.retreatToPrevious(currentTime: 1.0), .restartCurrentTrack)

        // Advance through queue
        XCTAssertEqual(
            controller.advanceToNext(isManualSkip: true),
            .playTrack(index: 1, track: tracks[1], reshuffledCycle: false)
        )
        XCTAssertEqual(
            controller.advanceToNext(isManualSkip: true),
            .playTrack(index: 2, track: tracks[2], reshuffledCycle: false)
        )
        // At end of queue with Repeat Off -> stopAtEndOfQueue
        XCTAssertEqual(controller.advanceToNext(isManualSkip: true), .stopAtEndOfQueue)
        XCTAssertEqual(controller.currentIndex, 2)

        // Previous with elapsed <= 3.5s steps back to index 1
        XCTAssertEqual(controller.retreatToPrevious(currentTime: 1.2), .playTrack(index: 1, track: tracks[1]))
    }

    func testPreviousRestartsCurrentTrackWhenElapsedExceedsThreshold() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3])
        controller.play(track: tracks[2], inQueue: tracks)

        XCTAssertEqual(controller.retreatToPrevious(currentTime: 4.0), .restartCurrentTrack)
        XCTAssertEqual(controller.currentIndex, 2)
    }

    func testNextAndPreviousNavigationWithRepeatAll() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3])
        controller.repeatMode = .all
        controller.play(track: tracks[0], inQueue: tracks)

        // Previous at index 0 with Repeat All wraps to last track (index 2)
        XCTAssertEqual(controller.retreatToPrevious(currentTime: 0.5), .playTrack(index: 2, track: tracks[2]))
        XCTAssertEqual(controller.currentIndex, 2)

        // Next at last track (index 2) with Repeat All wraps to index 0
        XCTAssertEqual(
            controller.advanceToNext(isManualSkip: false),
            .playTrack(index: 0, track: tracks[0], reshuffledCycle: false)
        )
        XCTAssertEqual(controller.currentIndex, 0)
    }

    func testNextNavigationWithRepeatOneNaturalVsManualSkip() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3])
        controller.repeatMode = .one
        controller.play(track: tracks[0], inQueue: tracks)

        // Natural track completion in Repeat One replays index 0
        XCTAssertEqual(
            controller.advanceToNext(isManualSkip: false),
            .replayCurrent(index: 0, track: tracks[0])
        )
        XCTAssertEqual(controller.currentIndex, 0)

        // Manual Next tap in Repeat One advances to index 1
        XCTAssertEqual(
            controller.advanceToNext(isManualSkip: true),
            .playTrack(index: 1, track: tracks[1], reshuffledCycle: false)
        )
        XCTAssertEqual(controller.currentIndex, 1)
    }

    // MARK: - 6. Fisher–Yates Shuffle Correctness, Seeded Determinism & Restoration

    func testFisherYatesShuffleDeterministicWithSeededRNG() {
        let input = Array(1...12)
        var rng1 = SplitMix64RandomNumberGenerator(seed: 0x1234_5678_9ABC_DEF0)
        var rng2 = SplitMix64RandomNumberGenerator(seed: 0x1234_5678_9ABC_DEF0)
        var rngDifferent = SplitMix64RandomNumberGenerator(seed: 0xFEDC_BA98_7654_3210)

        let perm1 = FisherYatesShuffle.shuffled(input, using: &rng1)
        let perm2 = FisherYatesShuffle.shuffled(input, using: &rng2)
        let perm3 = FisherYatesShuffle.shuffled(input, using: &rngDifferent)

        XCTAssertEqual(perm1, perm2, "Same seed must produce identical Fisher-Yates permutation")
        XCTAssertNotEqual(perm1, perm3, "Different seed must produce distinct Fisher-Yates permutation")
        XCTAssertNotEqual(perm1, input, "Shuffled sequence must not remain sorted")
        XCTAssertEqual(perm1.sorted(), input, "Shuffled sequence must contain every original element exactly once")
    }

    func testFisherYatesShuffleSystemRNGContainsAllTracksExactlyOnceWithNoRepeats() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: Array(1...25))
        controller.playShuffled(tracks: tracks)

        XCTAssertTrue(controller.isShuffleEnabled)
        XCTAssertEqual(controller.count, 25)
        XCTAssertEqual(controller.currentIndex, 0)
        XCTAssertEqual(Set(controller.tracks.map(\.id)), Set(1...25))
        XCTAssertEqual(controller.unshuffledTracks.map(\.id), Array(1...25))
    }

    func testEnableShuffleKeepsCurrentTrackAtIndexZeroAndShufflesOnlyUpcomingTracks() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: Array(1...10))
        // Start playing track 5 (index 4) with shuffle OFF
        controller.play(track: tracks[4], inQueue: tracks)
        XCTAssertEqual(controller.currentIndex, 4)
        XCTAssertEqual(controller.currentTrack?.id, 5)

        var rng = SplitMix64RandomNumberGenerator(seed: 42)
        controller.setShuffleEnabled(true, using: &rng)

        XCTAssertTrue(controller.isShuffleEnabled)
        XCTAssertEqual(controller.currentIndex, 0, "Currently playing track must move to index 0 without restarting")
        XCTAssertEqual(controller.currentTrack?.id, 5, "Currently playing track must remain Track 5")
        XCTAssertEqual(controller.count, 10)
        XCTAssertEqual(Set(controller.tracks.map(\.id)), Set(1...10))
        XCTAssertNotEqual(controller.upcomingTracks.map(\.id), [1, 2, 3, 4, 6, 7, 8, 9, 10])
    }

    func testDisableShuffleRestoresCanonicalOrderAnchoredAtCurrentTrack() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: Array(1...10))
        controller.play(track: tracks[3], inQueue: tracks) // Playing Track 4

        var rng = SplitMix64RandomNumberGenerator(seed: 101)
        controller.setShuffleEnabled(true, using: &rng)
        XCTAssertEqual(controller.currentTrack?.id, 4)
        XCTAssertEqual(controller.currentIndex, 0)

        // Advance two tracks into the shuffled sequence
        _ = controller.advanceToNext(isManualSkip: true, using: &rng)
        _ = controller.advanceToNext(isManualSkip: true, using: &rng)
        let activeTrackWhileShuffled = controller.currentTrack!

        // Disable shuffle: must restore canonical order [1...10] and anchor currentIndex on activeTrack
        controller.setShuffleEnabled(false, using: &rng)
        XCTAssertFalse(controller.isShuffleEnabled)
        XCTAssertEqual(controller.tracks.map(\.id), Array(1...10))
        XCTAssertEqual(controller.currentTrack?.id, activeTrackWhileShuffled.id)
        XCTAssertEqual(controller.currentIndex, Int(activeTrackWhileShuffled.id) - 1)
    }

    func testReEnableShuffleGeneratesFreshPermutation() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: Array(1...12))
        controller.play(track: tracks[0], inQueue: tracks)

        var rng = SplitMix64RandomNumberGenerator(seed: 999)
        controller.setShuffleEnabled(true, using: &rng)
        let firstShuffleOrder = controller.tracks.map(\.id)

        controller.setShuffleEnabled(false, using: &rng)
        XCTAssertEqual(controller.tracks.map(\.id), Array(1...12))

        controller.setShuffleEnabled(true, using: &rng)
        let secondShuffleOrder = controller.tracks.map(\.id)

        XCTAssertEqual(firstShuffleOrder.first, 1)
        XCTAssertEqual(secondShuffleOrder.first, 1)
        XCTAssertNotEqual(firstShuffleOrder, secondShuffleOrder, "Re-enabling shuffle must generate a fresh permutation")
    }

    func testPlayNextWhileShuffledPersistsImmediatelyAfterCurrentWhenUnshuffled() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3, 4, 5])
        controller.play(track: tracks[1], inQueue: tracks) // Playing Track 2

        var rng = SplitMix64RandomNumberGenerator(seed: 777)
        controller.setShuffleEnabled(true, using: &rng)

        let inserted = makeTrack(id: 88)
        controller.playNext(inserted)
        XCTAssertEqual(controller.tracks[1].id, 88)

        // Turn shuffle OFF: Track 88 should still sit right after Track 2 in the restored order
        controller.setShuffleEnabled(false, using: &rng)
        XCTAssertEqual(controller.tracks.map(\.id), [1, 2, 88, 3, 4, 5])
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentTrack?.id, 2)
    }

    func testRepeatAllWithShuffleGeneratesNewCycleAndAvoidsBoundaryRepeat() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3, 4, 5])
        var rng = SplitMix64RandomNumberGenerator(seed: 2026)

        controller.repeatMode = .all
        controller.playShuffled(tracks: tracks, using: &rng)

        for cycle in 0..<25 {
            var visitedInCycle: [Int64] = [controller.currentTrack!.id]
            for _ in 1..<tracks.count {
                let step = controller.advanceToNext(isManualSkip: false, using: &rng)
                if case .playTrack(_, let t, let reshuffled) = step {
                    XCTAssertFalse(reshuffled)
                    visitedInCycle.append(t.id)
                } else {
                    XCTFail("Expected playTrack during shuffle cycle \(cycle)")
                }
            }
            // Every track must be played once before the cycle ends
            XCTAssertEqual(Set(visitedInCycle), Set([1, 2, 3, 4, 5]))
            let lastTrackOfCycle = visitedInCycle.last!

            // Advancing past the end of the cycle in Repeat All must reshuffle and avoid boundary repeat
            let wrapOutcome = controller.advanceToNext(isManualSkip: false, using: &rng)
            if case .playTrack(let newIdx, let firstTrackOfNewCycle, let reshuffled) = wrapOutcome {
                XCTAssertEqual(newIdx, 0)
                XCTAssertTrue(reshuffled)
                XCTAssertNotEqual(
                    firstTrackOfNewCycle.id,
                    lastTrackOfCycle,
                    "New shuffle cycle must not immediately repeat the last track of the previous cycle"
                )
            } else {
                XCTFail("Expected reshuffled cycle wrap on Repeat All")
            }
        }
    }

    func testFisherYatesStatisticalUniformityAcrossPermutations() {
        // 4 elements have 4! = 24 possible permutations.
        // Over 6,000 trials with an unbiased Fisher-Yates shuffle, each permutation is expected 250 times.
        let elements = [1, 2, 3, 4]
        let trials = 6_000
        let expectedPerBucket = Double(trials) / 24.0
        var counts: [[Int]: Int] = [:]
        var rng = SplitMix64RandomNumberGenerator(seed: 0xA021_C202_6BEE_F001)

        for _ in 0..<trials {
            let perm = FisherYatesShuffle.shuffled(elements, using: &rng)
            counts[perm, default: 0] += 1
        }

        XCTAssertEqual(counts.count, 24, "All 24 permutations of 4 items must be reachable")
        for (perm, count) in counts {
            // 5-sigma bound around 250 (std dev = sqrt(6000 * (1/24) * (23/24)) ≈ 15.48)
            XCTAssertGreaterThan(
                Double(count),
                expectedPerBucket - 65.0,
                "Permutation \(perm) occurred too infrequently (\(count))"
            )
            XCTAssertLessThan(
                Double(count),
                expectedPerBucket + 65.0,
                "Permutation \(perm) occurred too frequently (\(count))"
            )
        }
    }

    // MARK: - 7. Unsupported Tracks, Metadata Refresh & Persistence Restoration

    func testUnsupportedTracksAreFilteredOrRejectedGracefully() {
        var controller = PlaybackQueueController()
        let valid1 = makeTrack(id: 1, isSupported: true)
        let unsupported = makeTrack(id: 2, isSupported: false)
        let valid3 = makeTrack(id: 3, isSupported: true)

        controller.play(track: valid1, inQueue: [valid1, unsupported, valid3])
        XCTAssertEqual(controller.tracks.map(\.id), [1, 3])
        XCTAssertEqual(controller.playNext(unsupported), .ignoredUnsupported)
        XCTAssertEqual(controller.addToQueue(unsupported), .ignoredUnsupported)
        XCTAssertEqual(controller.tracks.map(\.id), [1, 3])
    }

    func testMetadataRefreshUpdatesBothActiveAndUnshuffledEntriesInPlace() {
        var controller = PlaybackQueueController()
        let tracks = makeTracks(ids: [1, 2, 3])
        controller.play(track: tracks[0], inQueue: tracks)

        var rng = SplitMix64RandomNumberGenerator(seed: 55)
        controller.setShuffleEnabled(true, using: &rng)

        var favoritedTrack2 = tracks[1]
        favoritedTrack2.isFavorite = true
        controller.replaceTrackMetadata(favoritedTrack2)

        XCTAssertTrue(controller.entries.first(where: { $0.track.id == 2 })?.track.isFavorite == true)
        XCTAssertTrue(controller.unshuffledEntries.first(where: { $0.track.id == 2 })?.track.isFavorite == true)
    }

    func testPersistenceAndRestorationPreservesShuffleAndCanonicalOrderWithDuplicates() {
        var controller = PlaybackQueueController()
        let t1 = makeTrack(id: 1)
        let t2 = makeTrack(id: 2)
        let t3 = makeTrack(id: 3)

        // Restore a shuffled queue that contains duplicate copies of t2
        controller.restorePersistedState(
            tracks: [t3, t2, t1, t2],
            unshuffledTracks: [t1, t2, t2, t3],
            currentIndex: 1,
            isShuffleEnabled: true,
            repeatMode: .all
        )

        XCTAssertEqual(controller.tracks.map(\.id), [3, 2, 1, 2])
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentTrack?.id, 2)
        XCTAssertTrue(controller.isShuffleEnabled)
        XCTAssertEqual(controller.repeatMode, .all)

        // Turning shuffle OFF after restoration must restore [1, 2, 2, 3] and keep the first copy of t2 active
        var rng = SplitMix64RandomNumberGenerator(seed: 1)
        controller.setShuffleEnabled(false, using: &rng)
        XCTAssertEqual(controller.tracks.map(\.id), [1, 2, 2, 3])
        XCTAssertEqual(controller.currentIndex, 1)
        XCTAssertEqual(controller.currentTrack?.id, 2)
    }
}
