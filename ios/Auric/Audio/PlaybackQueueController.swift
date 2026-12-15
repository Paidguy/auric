import Foundation

// MARK: - Deterministic & System Random Number Generators

/// A fast, deterministic SplitMix64 pseudo-random number generator conforming to Swift's `RandomNumberGenerator`.
/// Used for reproducible unit tests and statistical shuffle verification while production defaults to `SystemRandomNumberGenerator`.
struct SplitMix64RandomNumberGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}

// MARK: - Unbiased Fisher–Yates (Knuth) Shuffle Algorithm

enum FisherYatesShuffle {
    /// Performs an in-place unbiased Fisher–Yates (Knuth) shuffle on `array` using the provided `RandomNumberGenerator`.
    /// Time complexity: O(n), space complexity: O(1). Every permutation of `n` elements has probability `1 / n!`.
    static func shuffleInPlace<T, R: RandomNumberGenerator>(
        _ array: inout [T],
        using rng: inout R
    ) {
        guard array.count > 1 else { return }
        for i in stride(from: array.count - 1, through: 1, by: -1) {
            let j = Int.random(in: 0...i, using: &rng)
            if i != j {
                array.swapAt(i, j)
            }
        }
    }

    /// Returns a new array shuffled via Fisher–Yates using Swift's `SystemRandomNumberGenerator`.
    static func shuffled<T>(_ array: [T]) -> [T] {
        var rng = SystemRandomNumberGenerator()
        return shuffled(array, using: &rng)
    }

    /// Returns a new array shuffled via Fisher–Yates using the provided `RandomNumberGenerator`.
    static func shuffled<T, R: RandomNumberGenerator>(
        _ array: [T],
        using rng: inout R
    ) -> [T] {
        var copy = array
        shuffleInPlace(&copy, using: &rng)
        return copy
    }

    /// Generates a complete Fisher–Yates shuffled cycle while preventing an immediate boundary repeat
    /// on the first element (e.g., avoiding the last track of the previous shuffle cycle).
    /// When a boundary collision occurs, swaps index `0` with a uniformly selected non-matching position in `1..<count`.
    static func shuffledCycle<T, R: RandomNumberGenerator>(
        _ array: [T],
        using rng: inout R,
        avoidFirstMatching: ((T) -> Bool)? = nil
    ) -> [T] {
        var copy = array
        shuffleInPlace(&copy, using: &rng)
        if let avoidFirstMatching, copy.count > 1, avoidFirstMatching(copy[0]) {
            let candidateIndices = (1..<copy.count).filter { !avoidFirstMatching(copy[$0]) }
            if !candidateIndices.isEmpty {
                let randomOffset = Int.random(in: 0..<candidateIndices.count, using: &rng)
                let swapIndex = candidateIndices[randomOffset]
                copy.swapAt(0, swapIndex)
            }
        }
        return copy
    }
}

// MARK: - Queue Entry Model

/// Represents a distinct slot in the playback queue.
/// Each slot has a unique `entryId` (`UUID`) so duplicate tracks in a queue or playlist
/// can be reordered, removed, tapped, or unshuffled without colliding on `track.id`.
struct QueueEntry: Identifiable, Equatable, Hashable, Sendable {
    let entryId: UUID
    var track: EffectiveTrack
    var isUserInserted: Bool

    var id: UUID { entryId }

    init(
        entryId: UUID = UUID(),
        track: EffectiveTrack,
        isUserInserted: Bool = false
    ) {
        self.entryId = entryId
        self.track = track
        self.isUserInserted = isUserInserted
    }
}

// MARK: - Queue Action & Result Types

enum QueueMutationOutcome: Equatable, Sendable {
    case ignoredUnsupported
    case startedNewQueue(EffectiveTrack)
    case updatedQueue(nextTrackChanged: Bool)
}

enum QueueRemovalOutcome: Equatable, Sendable {
    case noChange
    case queueEmptied
    case currentTrackRemoved(newIndex: Int, newTrack: EffectiveTrack)
    case nonCurrentTrackRemoved(nextTrackChanged: Bool)
}

enum QueueAdvanceOutcome: Equatable, Sendable {
    case stopAtEndOfQueue
    case replayCurrent(index: Int, track: EffectiveTrack)
    case playTrack(index: Int, track: EffectiveTrack, reshuffledCycle: Bool)
}

enum QueuePreviousOutcome: Equatable, Sendable {
    case none
    case restartCurrentTrack
    case playTrack(index: Int, track: EffectiveTrack)
}

// MARK: - Single-Source-of-Truth Playback Queue Controller

/// Manages the canonical playback queue, unshuffled order restoration, Fisher–Yates shuffle cycles,
/// repeat modes, and duplicate-safe queue mutations.
struct PlaybackQueueController: Sendable {
    /// Active playback order (past, current at `currentIndex`, and upcoming at `(currentIndex + 1)...`).
    private(set) var entries: [QueueEntry] = []

    /// Canonical unshuffled order preserved so turning shuffle OFF restores the original order
    /// anchored at the currently playing entry.
    private(set) var unshuffledEntries: [QueueEntry] = []

    /// Index of the currently active track inside `entries`.
    private(set) var currentIndex: Int = 0

    /// Whether shuffle mode is currently active.
    private(set) var isShuffleEnabled: Bool = false

    /// Active repeat mode (`.off`, `.all`, `.one`).
    var repeatMode: RepeatMode = .off

    // MARK: - Computed Properties

    var isEmpty: Bool {
        entries.isEmpty
    }

    var count: Int {
        entries.count
    }

    var tracks: [EffectiveTrack] {
        entries.map(\.track)
    }

    var unshuffledTracks: [EffectiveTrack] {
        unshuffledEntries.map(\.track)
    }

    var currentEntry: QueueEntry? {
        guard !entries.isEmpty, currentIndex >= 0, currentIndex < entries.count else {
            return nil
        }
        return entries[currentIndex]
    }

    var currentTrack: EffectiveTrack? {
        currentEntry?.track
    }

    var upcomingEntries: [QueueEntry] {
        guard !entries.isEmpty else { return [] }
        let start = max(0, currentIndex + 1)
        guard start < entries.count else { return [] }
        return Array(entries[start..<entries.count])
    }

    var upcomingTracks: [EffectiveTrack] {
        upcomingEntries.map(\.track)
    }

    /// Returns the index of the next track that would naturally play after `currentIndex`
    /// without mutating state (used for gapless pre-scheduling and crossfade deck preparation).
    func peekNextScheduledIndex() -> Int? {
        guard !entries.isEmpty else { return nil }
        switch repeatMode {
        case .one:
            return currentIndex
        case .off:
            let nextIdx = currentIndex + 1
            return nextIdx < entries.count ? nextIdx : nil
        case .all:
            let nextIdx = currentIndex + 1
            if nextIdx < entries.count {
                return nextIdx
            }
            // Note: When shuffle is enabled and we are on the final track of a Repeat-All cycle,
            // wrapping will trigger a fresh Fisher-Yates cycle on completion; returning nil here
            // avoids pre-scheduling a stale index-0 track before the new cycle is generated.
            if isShuffleEnabled && entries.count > 1 {
                return nil
            }
            return 0
        }
    }

    func peekNextScheduledEntryId() -> UUID? {
        guard let idx = peekNextScheduledIndex(), idx >= 0, idx < entries.count else {
            return nil
        }
        return entries[idx].entryId
    }

    // MARK: - Loading & Starting Playback

    /// Loads or switches playback to `track` within `contextTracks` using `SystemRandomNumberGenerator`.
    @discardableResult
    mutating func play(
        track: EffectiveTrack,
        inQueue contextTracks: [EffectiveTrack]? = nil
    ) -> EffectiveTrack? {
        var rng = SystemRandomNumberGenerator()
        return play(track: track, inQueue: contextTracks, using: &rng)
    }

    /// Loads or switches playback to `track` within `contextTracks` using an injectable `RandomNumberGenerator`.
    /// If `isShuffleEnabled` is true and a new queue context is loaded, `track` is kept at index `0`
    /// while all other eligible tracks (including duplicate instances of the same song) are shuffled via Fisher–Yates.
    @discardableResult
    mutating func play<R: RandomNumberGenerator>(
        track: EffectiveTrack,
        inQueue contextTracks: [EffectiveTrack]? = nil,
        using rng: inout R
    ) -> EffectiveTrack? {
        guard track.isSupported else { return nil }

        if let contextTracks {
            var supported = contextTracks.filter(\.isSupported)
            if !supported.contains(where: { $0.id == track.id }) {
                supported.insert(track, at: 0)
            }

            let freshEntries = supported.map { QueueEntry(track: $0, isUserInserted: false) }
            unshuffledEntries = freshEntries

            let anchorIndex = freshEntries.firstIndex(where: { $0.track.id == track.id }) ?? 0
            let anchorEntry = freshEntries[anchorIndex]

            if isShuffleEnabled && freshEntries.count > 1 {
                var remaining = freshEntries
                remaining.remove(at: anchorIndex)
                FisherYatesShuffle.shuffleInPlace(&remaining, using: &rng)
                entries = [anchorEntry] + remaining
                currentIndex = 0
            } else {
                entries = freshEntries
                currentIndex = anchorIndex
            }
            return currentTrack
        } else {
            // No new queue context supplied: locate in existing queue or start a single-track queue
            if let existingUpcomingIndex = (max(0, currentIndex)..<entries.count).first(where: { entries[$0].track.id == track.id }) {
                currentIndex = existingUpcomingIndex
                return currentTrack
            } else if let anyExistingIndex = entries.firstIndex(where: { $0.track.id == track.id }) {
                currentIndex = anyExistingIndex
                return currentTrack
            } else {
                let single = QueueEntry(track: track, isUserInserted: false)
                entries = [single]
                unshuffledEntries = [single]
                currentIndex = 0
                return currentTrack
            }
        }
    }

    /// Directly selects and plays the queue item at `index` in the existing queue without reshuffling.
    /// Safe when duplicate songs exist in the queue.
    @discardableResult
    mutating func playEntry(at index: Int) -> EffectiveTrack? {
        guard index >= 0, index < entries.count else { return nil }
        guard entries[index].track.isSupported else { return nil }
        currentIndex = index
        return entries[index].track
    }

    /// Directly selects and plays the queue item with `entryId` in the existing queue without reshuffling.
    @discardableResult
    mutating func playEntry(id entryId: UUID) -> EffectiveTrack? {
        guard let idx = entries.firstIndex(where: { $0.entryId == entryId }) else { return nil }
        return playEntry(at: idx)
    }

    /// Starts a new Fisher–Yates shuffled playback session from `tracks` using `SystemRandomNumberGenerator`.
    @discardableResult
    mutating func playShuffled(tracks: [EffectiveTrack]) -> EffectiveTrack? {
        var rng = SystemRandomNumberGenerator()
        return playShuffled(tracks: tracks, using: &rng)
    }

    /// Starts a new Fisher–Yates shuffled playback session from `tracks` using an injectable `RandomNumberGenerator`.
    /// Preserves `unshuffledEntries` so disabling shuffle restores the original collection order.
    @discardableResult
    mutating func playShuffled<R: RandomNumberGenerator>(
        tracks: [EffectiveTrack],
        using rng: inout R
    ) -> EffectiveTrack? {
        let supported = tracks.filter(\.isSupported)
        guard !supported.isEmpty else { return nil }

        let previousTrackId = currentTrack?.id
        let freshEntries = supported.map { QueueEntry(track: $0, isUserInserted: false) }
        unshuffledEntries = freshEntries
        isShuffleEnabled = true

        entries = FisherYatesShuffle.shuffledCycle(
            freshEntries,
            using: &rng,
            avoidFirstMatching: previousTrackId != nil ? { $0.track.id == previousTrackId } : nil
        )
        currentIndex = 0
        return currentTrack
    }

    // MARK: - Queue Insertion (Play Next & Add to Queue)

    /// Inserts `track` immediately after the currently playing song (`currentIndex + 1`).
    /// If the queue is currently empty, starts a new queue with `track` at index `0`.
    @discardableResult
    mutating func playNext(_ track: EffectiveTrack) -> QueueMutationOutcome {
        guard track.isSupported else { return .ignoredUnsupported }
        let newEntry = QueueEntry(track: track, isUserInserted: true)

        if entries.isEmpty {
            entries = [newEntry]
            unshuffledEntries = [newEntry]
            currentIndex = 0
            return .startedNewQueue(newEntry.track)
        }

        let insertIndex = min(entries.count, max(0, currentIndex + 1))
        entries.insert(newEntry, at: insertIndex)

        // Also insert into canonical unshuffledEntries right after the current entry so turning shuffle OFF
        // keeps the user's "Play Next" track immediately after the current track.
        if let activeId = currentEntry?.entryId,
           let canonicalCurrentIdx = unshuffledEntries.firstIndex(where: { $0.entryId == activeId }) {
            unshuffledEntries.insert(newEntry, at: min(unshuffledEntries.count, canonicalCurrentIdx + 1))
        } else {
            unshuffledEntries.append(newEntry)
        }

        return .updatedQueue(nextTrackChanged: true)
    }

    /// Appends `track` to the end of the playback queue.
    /// If the queue is currently empty, starts a new queue with `track` at index `0`.
    @discardableResult
    mutating func addToQueue(_ track: EffectiveTrack) -> QueueMutationOutcome {
        guard track.isSupported else { return .ignoredUnsupported }
        let newEntry = QueueEntry(track: track, isUserInserted: true)

        if entries.isEmpty {
            entries = [newEntry]
            unshuffledEntries = [newEntry]
            currentIndex = 0
            return .startedNewQueue(newEntry.track)
        }

        let oldNextId = peekNextScheduledEntryId()
        entries.append(newEntry)
        unshuffledEntries.append(newEntry)
        let newNextId = peekNextScheduledEntryId()

        return .updatedQueue(nextTrackChanged: oldNextId != newNextId)
    }

    // MARK: - Reordering, Removal & Clearing

    /// Moves queue items from `source` indices to `destination` index while keeping `currentIndex`
    /// locked to the exact `entryId` of the currently playing song (even when duplicate tracks exist).
    @discardableResult
    mutating func moveQueueItem(from source: IndexSet, to destination: Int) -> QueueMutationOutcome {
        guard !entries.isEmpty else { return .updatedQueue(nextTrackChanged: false) }
        let validSource = IndexSet(source.filter { $0 >= 0 && $0 < entries.count })
        guard !validSource.isEmpty else { return .updatedQueue(nextTrackChanged: false) }

        let activeEntryId = currentEntry?.entryId
        let oldNextId = peekNextScheduledEntryId()

        let movingItems = validSource.map { entries[$0] }
        for idx in validSource.sorted(by: >) {
            entries.remove(at: idx)
        }
        let adjustedDestination = min(
            entries.count,
            max(0, destination - validSource.filter { $0 < destination }.count)
        )
        entries.insert(contentsOf: movingItems, at: adjustedDestination)

        if let activeEntryId,
           let updatedCurrentIdx = entries.firstIndex(where: { $0.entryId == activeEntryId }) {
            currentIndex = updatedCurrentIdx
        } else {
            currentIndex = min(max(0, currentIndex), max(0, entries.count - 1))
        }

        if !isShuffleEnabled {
            unshuffledEntries = entries
        }

        let newNextId = peekNextScheduledEntryId()
        return .updatedQueue(nextTrackChanged: oldNextId != newNextId)
    }

    /// Removes queue items at `offsets`, updating `currentIndex` by `entryId` and reporting whether
    /// the currently playing track was removed or the next scheduled track changed.
    @discardableResult
    mutating func removeFromQueue(at offsets: IndexSet) -> QueueRemovalOutcome {
        guard !entries.isEmpty else { return .noChange }
        let validOffsets = offsets.filter { $0 >= 0 && $0 < entries.count }
        guard !validOffsets.isEmpty else { return .noChange }

        let activeEntryId = currentEntry?.entryId
        let oldNextId = peekNextScheduledEntryId()
        let wasRemovingCurrent = validOffsets.contains(currentIndex)
        let removedBeforeCurrent = validOffsets.filter { $0 < currentIndex }.count
        let removedEntryIds = Set(validOffsets.map { entries[$0].entryId })

        for idx in validOffsets.sorted(by: >) {
            entries.remove(at: idx)
        }
        unshuffledEntries.removeAll { removedEntryIds.contains($0.entryId) }

        if entries.isEmpty {
            currentIndex = 0
            return .queueEmptied
        }

        if wasRemovingCurrent {
            let nextSlot = min(entries.count - 1, max(0, currentIndex - removedBeforeCurrent))
            currentIndex = nextSlot
            return .currentTrackRemoved(newIndex: currentIndex, newTrack: entries[currentIndex].track)
        } else {
            if let activeEntryId,
               let updatedCurrentIdx = entries.firstIndex(where: { $0.entryId == activeEntryId }) {
                currentIndex = updatedCurrentIdx
            } else {
                currentIndex = min(entries.count - 1, max(0, currentIndex - removedBeforeCurrent))
            }
            let newNextId = peekNextScheduledEntryId()
            return .nonCurrentTrackRemoved(nextTrackChanged: oldNextId != newNextId)
        }
    }

    /// Clears all tracks except the currently playing track, placing the current track at index `0`.
    @discardableResult
    mutating func clearUpNext() -> Bool {
        guard !entries.isEmpty, let current = currentEntry else { return false }
        let hadOtherTracks = entries.count > 1
        entries = [current]
        unshuffledEntries = [current]
        currentIndex = 0
        return hadOtherTracks
    }

    /// Resets the entire queue to empty.
    mutating func clearAll() {
        entries.removeAll()
        unshuffledEntries.removeAll()
        currentIndex = 0
    }

    // MARK: - Shuffle Toggling (Fisher–Yates & Canonical Order Restoration)

    /// Toggles shuffle mode ON or OFF using `SystemRandomNumberGenerator`.
    mutating func toggleShuffle() {
        var rng = SystemRandomNumberGenerator()
        toggleShuffle(using: &rng)
    }

    /// Toggles shuffle mode ON or OFF using an injectable `RandomNumberGenerator`.
    mutating func toggleShuffle<R: RandomNumberGenerator>(using rng: inout R) {
        setShuffleEnabled(!isShuffleEnabled, using: &rng)
    }

    /// Sets shuffle mode to `enabled` using `SystemRandomNumberGenerator`.
    mutating func setShuffleEnabled(_ enabled: Bool) {
        var rng = SystemRandomNumberGenerator()
        setShuffleEnabled(enabled, using: &rng)
    }

    /// Sets shuffle mode to `enabled` using an injectable `RandomNumberGenerator`.
    /// - When enabling shuffle:
    ///   - Preserves the canonical unshuffled order in `unshuffledEntries`.
    ///   - Keeps the currently playing entry at index `0`.
    ///   - Randomizes all remaining entries using the Fisher–Yates shuffle.
    /// - When disabling shuffle:
    ///   - Restores the original unshuffled order (`unshuffledEntries`) filtered to active entries.
    ///   - Sets `currentIndex` to the currently playing entry's exact position in the unshuffled order
    ///     without interrupting playback.
    mutating func setShuffleEnabled<R: RandomNumberGenerator>(
        _ enabled: Bool,
        using rng: inout R
    ) {
        isShuffleEnabled = enabled
        guard entries.count > 1, let current = currentEntry else { return }

        if enabled {
            // Ensure unshuffledEntries contains all current entries before shuffling
            syncUnshuffledEntriesWithActiveEntries()

            var remaining = entries.filter { $0.entryId != current.entryId }
            FisherYatesShuffle.shuffleInPlace(&remaining, using: &rng)
            entries = [current] + remaining
            currentIndex = 0
        } else {
            let activeMap = Dictionary(entries.map { ($0.entryId, $0) }, uniquingKeysWith: { first, _ in first })
            var restored: [QueueEntry] = []
            var seenIds = Set<UUID>()

            for canonicalEntry in unshuffledEntries {
                if let activeVersion = activeMap[canonicalEntry.entryId] {
                    restored.append(activeVersion)
                    seenIds.insert(activeVersion.entryId)
                }
            }
            // Append any entries that were inserted and not yet in unshuffledEntries
            for entry in entries where !seenIds.contains(entry.entryId) {
                restored.append(entry)
                seenIds.insert(entry.entryId)
            }

            entries = restored
            unshuffledEntries = restored
            currentIndex = entries.firstIndex(where: { $0.entryId == current.entryId }) ?? 0
        }
    }

    private mutating func syncUnshuffledEntriesWithActiveEntries() {
        if unshuffledEntries.isEmpty {
            unshuffledEntries = entries
            return
        }
        let activeMap = Dictionary(entries.map { ($0.entryId, $0) }, uniquingKeysWith: { first, _ in first })
        var synced: [QueueEntry] = []
        var seenIds = Set<UUID>()

        for item in unshuffledEntries {
            if let active = activeMap[item.entryId] {
                synced.append(active)
                seenIds.insert(active.entryId)
            }
        }
        for item in entries where !seenIds.contains(item.entryId) {
            synced.append(item)
            seenIds.insert(item.entryId)
        }
        unshuffledEntries = synced
    }

    // MARK: - Transport Navigation (Next & Previous)

    /// Advances to the next track according to the active queue, shuffle, and repeat modes
    /// using `SystemRandomNumberGenerator`.
    mutating func advanceToNext(isManualSkip: Bool) -> QueueAdvanceOutcome {
        var rng = SystemRandomNumberGenerator()
        return advanceToNext(isManualSkip: isManualSkip, using: &rng)
    }

    /// Advances to the next track according to the active queue, shuffle, and repeat modes
    /// using an injectable `RandomNumberGenerator`.
    /// When a shuffle cycle completes and `repeatMode == .all`, generates a fresh Fisher–Yates
    /// permutation while preventing the last track of the completed cycle from immediately repeating at index `0`.
    mutating func advanceToNext<R: RandomNumberGenerator>(
        isManualSkip: Bool,
        using rng: inout R
    ) -> QueueAdvanceOutcome {
        guard !entries.isEmpty else { return .stopAtEndOfQueue }

        if !isManualSkip && repeatMode == .one {
            let clamped = min(max(0, currentIndex), entries.count - 1)
            currentIndex = clamped
            return .replayCurrent(index: clamped, track: entries[clamped].track)
        }

        if currentIndex + 1 < entries.count {
            currentIndex += 1
            return .playTrack(index: currentIndex, track: entries[currentIndex].track, reshuffledCycle: false)
        }

        // Reached the end of the queue
        switch repeatMode {
        case .all:
            if isShuffleEnabled && entries.count > 1 {
                let lastPlayedTrackId = entries[currentIndex].track.id
                let basePool = unshuffledEntries.count == entries.count ? unshuffledEntries : entries
                entries = FisherYatesShuffle.shuffledCycle(
                    basePool,
                    using: &rng,
                    avoidFirstMatching: { $0.track.id == lastPlayedTrackId }
                )
                currentIndex = 0
                return .playTrack(index: 0, track: entries[0].track, reshuffledCycle: true)
            } else {
                currentIndex = 0
                return .playTrack(index: 0, track: entries[0].track, reshuffledCycle: false)
            }
        case .one:
            if isManualSkip {
                // Manual skip at the very end of the queue in Repeat One replays the current track
                return .replayCurrent(index: currentIndex, track: entries[currentIndex].track)
            }
            return .replayCurrent(index: currentIndex, track: entries[currentIndex].track)
        case .off:
            return .stopAtEndOfQueue
        }
    }

    /// Determines the action for the Previous transport button.
    mutating func retreatToPrevious(
        currentTime: TimeInterval,
        restartThreshold: TimeInterval = 3.5
    ) -> QueuePreviousOutcome {
        guard !entries.isEmpty else { return .none }

        if currentTime > restartThreshold {
            return .restartCurrentTrack
        }

        if currentIndex > 0 {
            currentIndex -= 1
            return .playTrack(index: currentIndex, track: entries[currentIndex].track)
        }

        if repeatMode == .all && entries.count > 1 {
            currentIndex = entries.count - 1
            return .playTrack(index: currentIndex, track: entries[currentIndex].track)
        }

        return .restartCurrentTrack
    }

    // MARK: - Metadata Refresh & Persistence Restoration

    /// Updates track metadata in-place across all matching entries without changing `entryId` or queue order.
    mutating func replaceTrackMetadata(_ updatedTrack: EffectiveTrack) {
        for idx in entries.indices where entries[idx].track.id == updatedTrack.id {
            entries[idx].track = updatedTrack
        }
        for idx in unshuffledEntries.indices where unshuffledEntries[idx].track.id == updatedTrack.id {
            unshuffledEntries[idx].track = updatedTrack
        }
    }

    /// Replaces the entire active queue from updated library track metadata (e.g., after a database refresh),
    /// preserving all existing `entryId`s and user-inserted flags.
    mutating func refreshMetadata(from libraryTrackById: [Int64: EffectiveTrack]) {
        for idx in entries.indices {
            if let fresh = libraryTrackById[entries[idx].track.id] {
                entries[idx].track = fresh
            }
        }
        for idx in unshuffledEntries.indices {
            if let fresh = libraryTrackById[unshuffledEntries[idx].track.id] {
                unshuffledEntries[idx].track = fresh
            }
        }
    }

    /// Restores queue state from persisted session data, preserving duplicate track instances and
    /// canonical unshuffled order mapping.
    mutating func restorePersistedState(
        tracks: [EffectiveTrack],
        unshuffledTracks: [EffectiveTrack]?,
        currentIndex restoredIndex: Int,
        isShuffleEnabled restoredShuffle: Bool,
        repeatMode restoredRepeatMode: RepeatMode
    ) {
        let supported = tracks.filter(\.isSupported)
        guard !supported.isEmpty else {
            clearAll()
            isShuffleEnabled = restoredShuffle
            repeatMode = restoredRepeatMode
            return
        }

        let activeEntries = supported.map { QueueEntry(track: $0, isUserInserted: false) }
        entries = activeEntries
        currentIndex = min(max(0, restoredIndex), activeEntries.count - 1)
        isShuffleEnabled = restoredShuffle
        repeatMode = restoredRepeatMode

        if let unshuffledTracks, !unshuffledTracks.isEmpty {
            // Match each unshuffled track to a corresponding QueueEntry from activeEntries
            // by consuming from a bucket per track.id so duplicate tracks maintain 1-to-1 entryId identity.
            var buckets: [Int64: [QueueEntry]] = [:]
            for entry in activeEntries {
                buckets[entry.track.id, default: []].append(entry)
            }

            var reconstructedCanonical: [QueueEntry] = []
            var matchedIds = Set<UUID>()

            for canonicalTrack in unshuffledTracks where canonicalTrack.isSupported {
                if var list = buckets[canonicalTrack.id], !list.isEmpty {
                    let matchedEntry = list.removeFirst()
                    buckets[canonicalTrack.id] = list
                    reconstructedCanonical.append(matchedEntry)
                    matchedIds.insert(matchedEntry.entryId)
                }
            }

            for entry in activeEntries where !matchedIds.contains(entry.entryId) {
                reconstructedCanonical.append(entry)
            }

            unshuffledEntries = reconstructedCanonical
        } else {
            unshuffledEntries = activeEntries
        }
    }
}
