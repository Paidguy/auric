import AVFoundation
import Foundation
import ImageIO
import MediaPlayer
import Observation
import UIKit

enum RepeatMode: String, Codable, CaseIterable, Sendable {
    case off
    case all
    case one

    var systemImage: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }

    var label: String {
        switch self {
        case .off: return "Off"
        case .all: return "Repeat All"
        case .one: return "Repeat One"
        }
    }
}

enum SleepTimerOption: String, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case min15 = "15 Minutes"
    case min30 = "30 Minutes"
    case min45 = "45 Minutes"
    case min60 = "1 Hour"
    case endOfTrack = "End of Current Track"

    var id: String { rawValue }

    var durationSeconds: TimeInterval? {
        switch self {
        case .off: return nil
        case .min15: return 15 * 60
        case .min30: return 30 * 60
        case .min45: return 45 * 60
        case .min60: return 60 * 60
        case .endOfTrack: return nil
        }
    }
}

enum ReplayGainMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case smart = "Smart (Auto)"
    case track = "Track Gain"
    case album = "Album Gain"

    var id: String { rawValue }
}

enum EQPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case flat = "Flat"
    case referenceMonitor = "Studio Reference"
    case warmTube = "Warm Tube Analog"
    case acoustic = "Acoustic"
    case bassBoost = "Bass Boost"
    case classical = "Classical"
    case electronic = "Electronic"
    case vocal = "Vocal Clarity"
    case lateNight = "Late Night"
    case custom = "Custom"

    var id: String { rawValue }

    static let bandFrequenciesLabels = ["60 Hz", "230 Hz", "910 Hz", "3.6 kHz", "10 kHz", "16 kHz"]
    static let bandFrequenciesHz: [Float] = [60, 230, 910, 3600, 10000, 16000]

    /// 6-band gains in dB: [60Hz, 230Hz, 910Hz, 3.6kHz, 10kHz, 16kHz]
    var gainsDb: [Float] {
        switch self {
        case .flat:             return [0, 0, 0, 0, 0, 0]
        case .referenceMonitor: return [1.0, 0.5, 0.0, 0.5, 1.5, 1.0]
        case .warmTube:         return [2.5, 3.0, 1.0, -0.5, -1.0, -1.5]
        case .acoustic:         return [3.0, 2.0, 0.5, 2.0, 2.5, 2.0]
        case .bassBoost:        return [5.5, 4.0, 0.0, 0.0, 0.0, 0.0]
        case .classical:        return [2.5, 1.5, -1.0, 1.5, 3.0, 3.5]
        case .electronic:       return [4.5, 3.0, -1.0, 1.5, 3.5, 4.0]
        case .vocal:            return [-2.0, 0.0, 3.5, 4.0, 1.5, 0.0]
        case .lateNight:        return [3.0, 2.0, 1.5, 1.0, -1.5, -2.5]
        case .custom:           return [0, 0, 0, 0, 0, 0]
        }
    }
}

struct PersistedQueueState: Codable, Equatable, Sendable {
    var trackIds: [Int64]
    var unshuffledTrackIds: [Int64]? = nil
    var currentIndex: Int
    var elapsedSeconds: Double
    var isShuffleEnabled: Bool
    var repeatMode: RepeatMode
}

@Observable
@MainActor
final class AudioPlayerEngine {
    // MARK: - Single-Source-of-Truth Queue Controller & Observable Playback State
    private(set) var queueController = PlaybackQueueController()
    var currentTrack: EffectiveTrack?
    var queue: [EffectiveTrack] = []
    var queueEntries: [QueueEntry] = []
    var currentIndex: Int = -1
    var history: [EffectiveTrack] = []

    var isPlaying: Bool = false
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var outputLatency: TimeInterval = 0
    var currentAudioLevel: Float = 0.0
    var currentPeakLevel: Float = 0.0
    var currentLeftLevel: Float = 0.0
    var currentRightLevel: Float = 0.0
    var appliedReplayGainDb: Float = 0.0

    // MARK: - A–B Section Loop State
    var abLoopStart: TimeInterval?
    var abLoopEnd: TimeInterval?

    var isABLoopActive: Bool {
        if let start = abLoopStart, let end = abLoopEnd, end > start + 0.4 {
            return true
        }
        return false
    }

    private var isSyncingQueueObservables: Bool = false

    var isShuffleEnabled: Bool = false {
        didSet {
            MPRemoteCommandCenter.shared().changeShuffleModeCommand.currentShuffleType = isShuffleEnabled ? .items : .off
            guard !isSyncingQueueObservables else { return }
            if queueController.isShuffleEnabled != isShuffleEnabled {
                queueController.setShuffleEnabled(isShuffleEnabled)
                syncObservableQueueState()
                invalidatePreScheduledNextTrack()
            }
            saveQueueState()
        }
    }
    var repeatMode: RepeatMode = .off {
        didSet {
            switch repeatMode {
            case .off:
                MPRemoteCommandCenter.shared().changeRepeatModeCommand.currentRepeatType = .off
            case .all:
                MPRemoteCommandCenter.shared().changeRepeatModeCommand.currentRepeatType = .all
            case .one:
                MPRemoteCommandCenter.shared().changeRepeatModeCommand.currentRepeatType = .one
            }
            guard !isSyncingQueueObservables else { return }
            if queueController.repeatMode != repeatMode {
                queueController.repeatMode = repeatMode
                invalidatePreScheduledNextTrack()
            }
            saveQueueState()
        }
    }

    // MARK: - Sleep Timer State
    var sleepTimerOption: SleepTimerOption = .off
    var sleepTimerRemainingSeconds: TimeInterval?

    // MARK: - Audio Settings (Bit-Perfect ON by default)
    var bitPerfectMode: Bool = true {
        didSet {
            UserDefaults.standard.set(bitPerfectMode, forKey: "auric.bitPerfectMode")
            if bitPerfectMode && isDualDeckCrossfading {
                cancelDualDeckCrossfade()
            }
            applyDSPAndRefreshSignalPath()
        }
    }
    var gaplessEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(gaplessEnabled, forKey: "auric.gaplessEnabled")
            refreshSignalPath()
        }
    }
    var replayGainEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(replayGainEnabled, forKey: "auric.replayGainEnabled")
            applyDSPAndRefreshSignalPath()
        }
    }
    var replayGainMode: ReplayGainMode = .smart {
        didSet {
            UserDefaults.standard.set(replayGainMode.rawValue, forKey: "auric.replayGainMode")
            applyDSPAndRefreshSignalPath()
        }
    }
    var eqEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(eqEnabled, forKey: "auric.eqEnabled")
            applyDSPAndRefreshSignalPath()
        }
    }
    var eqPreset: EQPreset = .flat {
        didSet {
            UserDefaults.standard.set(eqPreset.rawValue, forKey: "auric.eqPreset")
            if eqPreset != .custom {
                customEQGainsDb = eqPreset.gainsDb
            }
            applyDSPAndRefreshSignalPath()
        }
    }
    var customEQGainsDb: [Float] = [0, 0, 0, 0, 0, 0] {
        didSet {
            UserDefaults.standard.set(customEQGainsDb.map { Double($0) }, forKey: "auric.customEQGainsDb")
            applyDSPAndRefreshSignalPath()
        }
    }
    var preampGainDb: Float = 0.0 {
        didSet {
            UserDefaults.standard.set(Double(preampGainDb), forKey: "auric.preampGainDb")
            applyDSPAndRefreshSignalPath()
        }
    }
    var stereoBalance: Float = 0.0 {
        didSet {
            let clamped = max(-1.0, min(1.0, stereoBalance))
            if stereoBalance != clamped {
                stereoBalance = clamped
                return
            }
            UserDefaults.standard.set(Double(stereoBalance), forKey: "auric.stereoBalance")
            applyDSPAndRefreshSignalPath()
        }
    }
    var activeEQGainsDb: [Float] {
        eqPreset == .custom ? customEQGainsDb : eqPreset.gainsDb
    }

    func updateEQBand(index: Int, gainDb: Float) {
        guard index >= 0 && index < 6 else { return }
        var updated = activeEQGainsDb
        updated[index] = max(-12.0, min(12.0, gainDb))
        customEQGainsDb = updated
        if eqPreset != .custom {
            eqPreset = .custom
        }
    }
    var crossfadeEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(crossfadeEnabled, forKey: "auric.crossfadeEnabled")
            if !crossfadeEnabled && isDualDeckCrossfading {
                cancelDualDeckCrossfade()
            }
            applyDSPAndRefreshSignalPath()
        }
    }
    var crossfadeSeconds: Double = 4.0 {
        didSet {
            UserDefaults.standard.set(crossfadeSeconds, forKey: "auric.crossfadeSeconds")
        }
    }
    var preferredBufferMilliseconds: Double = 30.0 {
        didSet {
            UserDefaults.standard.set(preferredBufferMilliseconds, forKey: "auric.preferredBufferMs")
            try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(preferredBufferMilliseconds / 1000.0)
            refreshSignalPath()
        }
    }

    var signalPath: SignalPathSnapshot = SignalPathSnapshot.evaluate(
        track: nil,
        sessionSampleRate: 44_100,
        outputLatency: 0,
        currentRoute: AVAudioSession.sharedInstance().currentRoute,
        mixerVolume: 1.0,
        bitPerfectModeEnabled: true,
        replayGainEnabled: false,
        eqEnabled: false,
        crossfadeEnabled: false
    )

    var playbackErrorBanner: String?

    // MARK: - Private Dual-Deck Audio Graph & Decoder State
    private let engine = AVAudioEngine()
    private let primaryPlayerNode = AVAudioPlayerNode()
    private let secondaryPlayerNode = AVAudioPlayerNode()
    private let deckMixerNode = AVAudioMixerNode()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 6)

    private var isPrimaryDeckActive: Bool = true
    private var activePlayerNode: AVAudioPlayerNode {
        isPrimaryDeckActive ? primaryPlayerNode : secondaryPlayerNode
    }
    private var inactivePlayerNode: AVAudioPlayerNode {
        isPrimaryDeckActive ? secondaryPlayerNode : primaryPlayerNode
    }

    private var currentGraphFormat: AVAudioFormat?
    private var activeDecoder: AudioDecoder?
    private var nextGaplessDecoder: AudioDecoder?
    private var isNextTrackPreScheduled = false

    // Dual-deck overlap crossfade state
    private var isDualDeckCrossfading = false
    private var crossfadeNextDecoder: AudioDecoder?
    private var crossfadeNextIndex: Int?
    private var crossfadeScheduledChunkCount: Int = 0

    private var baseSeekFrame: AVAudioFramePosition = 0
    private var scheduledChunkCount: Int = 0
    private var generationToken: UInt64 = 0
    private var positionTimer: Timer?
    private var currentArtworkImage: UIImage?
    private var lastSavedSecond: Int = -1
    private var nominalMixerVolume: Float = 1.0
    private var crossfadeTriggerLock: Bool = false
    private var trackStartFadeRemaining: Double = 0.0

    private let initialMicroChunkSeconds: Double = 0.22
    private let chunkDurationSeconds: Double = 1.2
    private let maxScheduledChunks: Int = 6
    private static let persistedQueueKey = "auric.persistedQueue.v1"

    var onResolveTrackURL: ((TrackRecord) -> URL?)?
    var onTrackFinishedListening: ((Int64, Double, Bool) -> Void)?
    var onTrackChanged: ((EffectiveTrack?) -> Void)?
    var onQueueToast: ((String, String) -> Void)?

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "auric.bitPerfectMode") != nil {
            self.bitPerfectMode = defaults.bool(forKey: "auric.bitPerfectMode")
        }
        if defaults.object(forKey: "auric.gaplessEnabled") != nil {
            self.gaplessEnabled = defaults.bool(forKey: "auric.gaplessEnabled")
        }
        self.replayGainEnabled = defaults.bool(forKey: "auric.replayGainEnabled")
        if let rgModeRaw = defaults.string(forKey: "auric.replayGainMode"),
           let rgMode = ReplayGainMode(rawValue: rgModeRaw) {
            self.replayGainMode = rgMode
        }
        self.eqEnabled = defaults.bool(forKey: "auric.eqEnabled")
        if let savedBands = defaults.array(forKey: "auric.customEQGainsDb") as? [Double], savedBands.count == 6 {
            self.customEQGainsDb = savedBands.map { Float($0) }
        }
        if let presetRaw = defaults.string(forKey: "auric.eqPreset"),
           let preset = EQPreset(rawValue: presetRaw) {
            self.eqPreset = preset
            if preset != .custom {
                self.customEQGainsDb = preset.gainsDb
            }
        }
        if defaults.object(forKey: "auric.preampGainDb") != nil {
            self.preampGainDb = Float(max(-12.0, min(6.0, defaults.double(forKey: "auric.preampGainDb"))))
        }
        if defaults.object(forKey: "auric.stereoBalance") != nil {
            self.stereoBalance = Float(max(-1.0, min(1.0, defaults.double(forKey: "auric.stereoBalance"))))
        }
        self.crossfadeEnabled = defaults.bool(forKey: "auric.crossfadeEnabled")
        if defaults.object(forKey: "auric.crossfadeSeconds") != nil {
            self.crossfadeSeconds = max(1.0, min(12.0, defaults.double(forKey: "auric.crossfadeSeconds")))
        }
        if defaults.object(forKey: "auric.preferredBufferMs") != nil {
            self.preferredBufferMilliseconds = max(10.0, min(100.0, defaults.double(forKey: "auric.preferredBufferMs")))
        }

        engine.attach(primaryPlayerNode)
        engine.attach(secondaryPlayerNode)
        engine.attach(deckMixerNode)
        engine.attach(eqNode)
        configureEQBands()
        setupNotifications()
        setupRemoteCommandCenter()
        startPositionTimer()
        refreshSignalPath()
    }

    private func configureEQBands() {
        let frequencies = EQPreset.bandFrequenciesHz
        let bandwidths: [Float] = [1.1, 1.0, 1.0, 1.0, 1.0, 1.1]
        for (index, band) in eqNode.bands.enumerated() where index < frequencies.count {
            if index == 0 {
                band.filterType = .lowShelf
            } else if index == frequencies.count - 1 {
                band.filterType = .highShelf
            } else {
                band.filterType = .parametric
            }
            band.frequency = frequencies[index]
            band.bandwidth = bandwidths[index]
            band.gain = 0.0
            band.bypass = true
        }
        eqNode.bypass = true
    }

    /// Synchronizes all observable queue properties (`queue`, `queueEntries`, `currentIndex`, `currentTrack`,
    /// `isShuffleEnabled`, `repeatMode`) from the single-source-of-truth `queueController`.
    private func syncObservableQueueState() {
        isSyncingQueueObservables = true
        defer { isSyncingQueueObservables = false }

        queueEntries = queueController.entries
        queue = queueController.tracks
        currentIndex = queueController.isEmpty ? -1 : queueController.currentIndex
        currentTrack = queueController.currentTrack
        if isShuffleEnabled != queueController.isShuffleEnabled {
            isShuffleEnabled = queueController.isShuffleEnabled
        }
        if repeatMode != queueController.repeatMode {
            repeatMode = queueController.repeatMode
        }
    }

    // MARK: - A–B Loop Controls

    func setABLoopStart(_ time: TimeInterval? = nil) {
        let point = max(0, min(duration, time ?? currentTime))
        abLoopStart = point
        if let end = abLoopEnd, end <= point + 0.4 {
            abLoopEnd = nil
        }
        onQueueToast?("Loop Start A Set (\(Formatters.formatDuration(point)))", "repeat.1.circle.fill")
    }

    func setABLoopEnd(_ time: TimeInterval? = nil) {
        let point = max(0, min(duration, time ?? currentTime))
        if abLoopStart == nil {
            abLoopStart = max(0, point - 5.0)
        }
        guard let start = abLoopStart else { return }
        if point > start + 0.4 {
            abLoopEnd = point
            onQueueToast?("A–B Loop Active (\(Formatters.formatDuration(start)) – \(Formatters.formatDuration(point)))", "repeat.circle.fill")
        } else {
            onQueueToast?("Loop End B must be after Start A", "exclamationmark.circle")
        }
    }

    func clearABLoop(silent: Bool = false) {
        let wasSet = (abLoopStart != nil || abLoopEnd != nil)
        abLoopStart = nil
        abLoopEnd = nil
        if wasSet && !silent {
            onQueueToast?("A–B Loop Cleared", "repeat.circle")
        }
    }

    // MARK: - Queue Persistence & Restoration

    func restorePersistedQueue(from availableTracks: [EffectiveTrack]) {
        guard currentTrack == nil,
              let data = UserDefaults.standard.data(forKey: Self.persistedQueueKey),
              let state = try? JSONDecoder().decode(PersistedQueueState.self, from: data) else {
            return
        }

        let trackMap = Dictionary(availableTracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let restoredTracks = state.trackIds.compactMap { trackMap[$0] }.filter { $0.isSupported }
        guard !restoredTracks.isEmpty else { return }

        let restoredUnshuffled: [EffectiveTrack]? = state.unshuffledTrackIds?.compactMap { trackMap[$0] }.filter { $0.isSupported }
        queueController.restorePersistedState(
            tracks: restoredTracks,
            unshuffledTracks: restoredUnshuffled,
            currentIndex: state.currentIndex,
            isShuffleEnabled: state.isShuffleEnabled,
            repeatMode: state.repeatMode
        )
        syncObservableQueueState()
        startTrack(at: queueController.currentIndex, startPaused: true)
        if state.elapsedSeconds > 1.0 {
            seek(to: state.elapsedSeconds)
        }
    }

    private var pendingSaveQueueTask: Task<Void, Never>?

    func saveQueueState(immediate: Bool = false) {
        if immediate {
            pendingSaveQueueTask?.cancel()
            performQueueSave()
            return
        }
        pendingSaveQueueTask?.cancel()
        pendingSaveQueueTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            self.performQueueSave()
        }
    }

    private func performQueueSave() {
        let ids = queueController.tracks.map(\.id)
        let unshuffledIds = queueController.unshuffledTracks.map(\.id)
        let state = PersistedQueueState(
            trackIds: ids,
            unshuffledTrackIds: unshuffledIds,
            currentIndex: max(0, queueController.currentIndex),
            elapsedSeconds: currentTime,
            isShuffleEnabled: queueController.isShuffleEnabled,
            repeatMode: queueController.repeatMode
        )
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: Self.persistedQueueKey)
        }
    }

    // MARK: - Sleep Timer

    func setSleepTimer(_ option: SleepTimerOption) {
        sleepTimerOption = option
        if let seconds = option.durationSeconds {
            sleepTimerRemainingSeconds = seconds
            onQueueToast?("Sleep Timer: \(option.rawValue)", "moon.zzz.fill")
        } else if option == .endOfTrack {
            sleepTimerRemainingSeconds = nil
            onQueueToast?("Sleep Timer: End of Track", "moon.zzz.fill")
        } else {
            sleepTimerRemainingSeconds = nil
            onQueueToast?("Sleep Timer Off", "moon.zzz")
        }
    }

    // MARK: - Queue Manipulation (Play, Play Next, Add to Queue, Reorder, Remove, Clear)

    func play(track: EffectiveTrack, inQueue tracks: [EffectiveTrack]? = nil) {
        guard track.isSupported else {
            playbackErrorBanner = track.unsupportedReason ?? "Unsupported audio format"
            return
        }
        queueController.play(track: track, inQueue: tracks)
        syncObservableQueueState()
        startTrack(at: queueController.currentIndex, startPaused: false)
    }

    /// Plays the specific queue slot at `index` in the existing queue without reshuffling or losing duplicate tracks.
    func playQueueItem(at index: Int) {
        guard queueController.playEntry(at: index) != nil else { return }
        syncObservableQueueState()
        startTrack(at: queueController.currentIndex, startPaused: false)
    }

    /// Plays the specific queue entry identified by `entryId` in the existing queue without reshuffling.
    func playQueueEntry(id entryId: UUID) {
        guard queueController.playEntry(id: entryId) != nil else { return }
        syncObservableQueueState()
        startTrack(at: queueController.currentIndex, startPaused: false)
    }

    func playShuffled(tracks: [EffectiveTrack]) {
        guard queueController.playShuffled(tracks: tracks) != nil else { return }
        syncObservableQueueState()
        startTrack(at: 0, startPaused: false)
    }

    func playNext(_ track: EffectiveTrack) {
        let outcome = queueController.playNext(track)
        switch outcome {
        case .ignoredUnsupported:
            playbackErrorBanner = track.unsupportedReason ?? "Unsupported audio format"
        case .startedNewQueue:
            syncObservableQueueState()
            startTrack(at: 0, startPaused: false)
        case .updatedQueue(let nextTrackChanged):
            syncObservableQueueState()
            if nextTrackChanged {
                invalidatePreScheduledNextTrack()
            }
            saveQueueState()
            onQueueToast?("Playing Next", "text.line.first.and.arrowtriangle.forward")
        }
    }

    func addToQueue(_ track: EffectiveTrack) {
        let outcome = queueController.addToQueue(track)
        switch outcome {
        case .ignoredUnsupported:
            playbackErrorBanner = track.unsupportedReason ?? "Unsupported audio format"
        case .startedNewQueue:
            syncObservableQueueState()
            startTrack(at: 0, startPaused: false)
        case .updatedQueue(let nextTrackChanged):
            syncObservableQueueState()
            if nextTrackChanged {
                invalidatePreScheduledNextTrack()
            }
            saveQueueState()
            onQueueToast?("Added to Queue", "text.line.last.and.arrowtriangle.forward")
        }
    }

    func moveQueueItem(from source: IndexSet, to destination: Int) {
        let outcome = queueController.moveQueueItem(from: source, to: destination)
        syncObservableQueueState()
        if case .updatedQueue(let nextTrackChanged) = outcome, nextTrackChanged {
            invalidatePreScheduledNextTrack()
        } else {
            invalidatePreScheduledNextTrack()
        }
        saveQueueState()
    }

    func removeFromQueue(at offsets: IndexSet) {
        let outcome = queueController.removeFromQueue(at: offsets)
        switch outcome {
        case .noChange:
            return
        case .queueEmptied:
            pause()
            activePlayerNode.stop()
            secondaryPlayerNode.stop()
            activeDecoder = nil
            currentTime = 0
            duration = 0
            syncObservableQueueState()
            invalidatePreScheduledNextTrack()
            updateNowPlayingInfo()
            saveQueueState()
        case .currentTrackRemoved(let newIndex, _):
            syncObservableQueueState()
            invalidatePreScheduledNextTrack()
            startTrack(at: newIndex, startPaused: !isPlaying)
        case .nonCurrentTrackRemoved:
            syncObservableQueueState()
            invalidatePreScheduledNextTrack()
            saveQueueState()
        }
    }

    func clearUpNext() {
        guard currentTrack != nil else {
            queueController.clearAll()
            syncObservableQueueState()
            saveQueueState()
            return
        }
        _ = queueController.clearUpNext()
        syncObservableQueueState()
        invalidatePreScheduledNextTrack()
        saveQueueState()
        onQueueToast?("Queue Cleared", "text.badge.minus")
    }

    /// Updates track metadata in-place across the active queue, unshuffled queue, current track, and history.
    func refreshQueueTrackMetadata(_ updatedTrack: EffectiveTrack) {
        queueController.replaceTrackMetadata(updatedTrack)
        for hIdx in history.indices where history[hIdx].id == updatedTrack.id {
            history[hIdx] = updatedTrack
        }
        syncObservableQueueState()
        updateNowPlayingInfo()
    }

    /// Updates all queue entries and history from a refreshed dictionary of library tracks.
    func refreshAllQueueMetadata(from availableTracks: [EffectiveTrack]) {
        let map = Dictionary(availableTracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        queueController.refreshMetadata(from: map)
        for hIdx in history.indices {
            if let fresh = map[history[hIdx].id] {
                history[hIdx] = fresh
            }
        }
        syncObservableQueueState()
        updateNowPlayingInfo()
    }

    private func invalidatePreScheduledNextTrack() {
        isNextTrackPreScheduled = false
        nextGaplessDecoder = nil
        if isDualDeckCrossfading {
            cancelDualDeckCrossfade()
        }
    }

    private func cancelDualDeckCrossfade() {
        inactivePlayerNode.stop()
        inactivePlayerNode.volume = 0.0
        activePlayerNode.volume = 1.0
        isDualDeckCrossfading = false
        crossfadeNextDecoder = nil
        crossfadeNextIndex = nil
        crossfadeScheduledChunkCount = 0
        crossfadeTriggerLock = false
    }

    // MARK: - Transport Controls

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func pause() {
        guard isPlaying else { return }
        activePlayerNode.pause()
        if isDualDeckCrossfading {
            inactivePlayerNode.pause()
        }
        isPlaying = false
        updateNowPlayingInfo()
        saveQueueState()
    }

    func resume() {
        guard currentTrack != nil else {
            if !queueController.isEmpty {
                startTrack(at: max(0, queueController.currentIndex), startPaused: false)
            }
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            if !engine.isRunning {
                try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
                if let sampleRate = activeDecoder?.sampleRate {
                    try session.setPreferredSampleRate(sampleRate)
                }
                try session.setPreferredIOBufferDuration(preferredBufferMilliseconds / 1000.0)
                try session.setActive(true)
                if let decoder = activeDecoder {
                    ensureGraphConnected(for: decoder.processingFormat)
                }
                try engine.start()
                if scheduledChunkCount == 0 {
                    scheduleChunksIfNeeded(token: generationToken, fastStart: true)
                }
            } else if scheduledChunkCount == 0 {
                scheduleChunksIfNeeded(token: generationToken, fastStart: true)
            }
            activePlayerNode.play()
            if isDualDeckCrossfading {
                inactivePlayerNode.play()
            }
            isPlaying = true
            playbackErrorBanner = nil
            updateNowPlayingInfo()
            let token = generationToken
            Task { @MainActor [weak self] in
                guard let self, self.generationToken == token else { return }
                self.scheduleChunksIfNeeded(token: token, fastStart: false)
                self.refreshSignalPath()
            }
        } catch {
            AppLogger.audio.error("Failed to resume engine: \(error.localizedDescription, privacy: .public)")
            playbackErrorBanner = "Audio engine could not start: \(error.localizedDescription)"
        }
    }

    func skipToNext() {
        guard !queueController.isEmpty else { return }
        let wasPlaying = isPlaying
        let outcome = queueController.advanceToNext(isManualSkip: true)
        syncObservableQueueState()

        switch outcome {
        case .playTrack(let nextIdx, _, _):
            startTrack(at: nextIdx, startPaused: !wasPlaying)
        case .replayCurrent(let idx, _):
            if activeDecoder != nil {
                seek(to: 0)
            } else {
                startTrack(at: idx, startPaused: !wasPlaying)
            }
        case .stopAtEndOfQueue:
            pause()
            seek(to: 0)
        }
    }

    func skipToPrevious() {
        let wasPlaying = isPlaying
        let outcome = queueController.retreatToPrevious(currentTime: currentTime, restartThreshold: 3.5)
        syncObservableQueueState()

        switch outcome {
        case .none:
            return
        case .restartCurrentTrack:
            seek(to: 0)
        case .playTrack(let prevIdx, _):
            startTrack(at: prevIdx, startPaused: !wasPlaying)
        }
    }

    func seek(to targetSeconds: TimeInterval) {
        guard let decoder = activeDecoder else { return }
        let clampedSeconds = max(0, min(targetSeconds, duration))
        let targetFrame = AVAudioFramePosition((clampedSeconds * decoder.sampleRate).rounded())

        generationToken &+= 1
        let currentToken = generationToken
        let wasPlaying = isPlaying

        if isDualDeckCrossfading {
            cancelDualDeckCrossfade()
        }
        activePlayerNode.stop()
        activePlayerNode.volume = 1.0
        scheduledChunkCount = 0
        isNextTrackPreScheduled = false
        nextGaplessDecoder = nil
        crossfadeTriggerLock = false

        do {
            try decoder.seek(toFrame: targetFrame)
            baseSeekFrame = targetFrame
            currentTime = clampedSeconds
            if wasPlaying || engine.isRunning {
                scheduleChunksIfNeeded(token: currentToken, fastStart: true)
            }
            if wasPlaying {
                if !engine.isRunning {
                    ensureGraphConnected(for: decoder.processingFormat)
                    try engine.start()
                }
                activePlayerNode.play()
                isPlaying = true
            }
            updateNowPlayingInfo()
            saveQueueState()
            if wasPlaying || engine.isRunning {
                Task { @MainActor [weak self] in
                    guard let self, self.generationToken == currentToken else { return }
                    self.scheduleChunksIfNeeded(token: currentToken, fastStart: false)
                }
            }
        } catch {
            AppLogger.audio.error("Seek failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func seekRelative(by deltaSeconds: TimeInterval) {
        guard duration > 0 else { return }
        seek(to: max(0, min(duration, currentTime + deltaSeconds)))
    }

    func toggleShuffle() {
        queueController.toggleShuffle()
        syncObservableQueueState()
        onQueueToast?(isShuffleEnabled ? "Shuffle On" : "Shuffle Off", "shuffle")
        invalidatePreScheduledNextTrack()
        saveQueueState()
    }

    func setShuffleEnabled(_ enabled: Bool) {
        guard queueController.isShuffleEnabled != enabled else { return }
        queueController.setShuffleEnabled(enabled)
        syncObservableQueueState()
        onQueueToast?(isShuffleEnabled ? "Shuffle On" : "Shuffle Off", "shuffle")
        invalidatePreScheduledNextTrack()
        saveQueueState()
    }

    func cycleRepeatMode() {
        let nextMode: RepeatMode
        switch repeatMode {
        case .off: nextMode = .all
        case .all: nextMode = .one
        case .one: nextMode = .off
        }
        queueController.repeatMode = nextMode
        syncObservableQueueState()
        invalidatePreScheduledNextTrack()
        saveQueueState()
        onQueueToast?(repeatMode.label == "Off" ? "Repeat Off" : repeatMode.label, repeatMode.systemImage)
    }

    // MARK: - Core Bit-Perfect Session & Zero-Restart Dual-Deck Graph Management

    private func formatsMatch(_ lhs: AVAudioFormat?, _ rhs: AVAudioFormat) -> Bool {
        guard let lhs else { return false }
        return abs(lhs.sampleRate - rhs.sampleRate) < 0.5 && lhs.channelCount == rhs.channelCount
    }

    private func ensureGraphConnected(for format: AVAudioFormat) {
        guard !formatsMatch(currentGraphFormat, format) else { return }

        if engine.isRunning {
            engine.stop()
        }
        engine.disconnectNodeOutput(primaryPlayerNode)
        engine.disconnectNodeOutput(secondaryPlayerNode)
        engine.disconnectNodeOutput(deckMixerNode)
        engine.disconnectNodeOutput(eqNode)

        engine.connect(primaryPlayerNode, to: deckMixerNode, fromBus: 0, toBus: 0, format: format)
        engine.connect(secondaryPlayerNode, to: deckMixerNode, fromBus: 0, toBus: 1, format: format)
        engine.connect(deckMixerNode, to: eqNode, format: format)
        engine.connect(eqNode, to: engine.mainMixerNode, format: format)
        deckMixerNode.outputVolume = 1.0
        currentGraphFormat = format
    }

    private func startTrack(at index: Int, startPaused: Bool, skipAttemptsRemaining: Int? = nil) {
        guard index >= 0 && index < queueController.count else { return }
        let previousActiveTrack = currentTrack
        let previousEntryId = queueController.currentEntry?.entryId
        let previousElapsedTime = currentTime

        _ = queueController.playEntry(at: index)
        syncObservableQueueState()
        let track = queue[index]
        let activeEntryId = queueController.currentEntry?.entryId
        let attemptsLeft = skipAttemptsRemaining ?? max(0, queueController.count - 1)

        guard track.isSupported else {
            playbackErrorBanner = "\(track.title): \(track.unsupportedReason ?? "Unsupported format")"
            if !startPaused && attemptsLeft > 0 {
                advancePastUnavailableTrack(failedTitle: track.title, startPaused: startPaused, attemptsLeft: attemptsLeft - 1)
            }
            return
        }

        guard let fileURL = onResolveTrackURL?(track.raw) ?? fallbackURL(for: track.raw) else {
            playbackErrorBanner = "Audio file unavailable (check external drive or folder permission)"
            if !startPaused && attemptsLeft > 0 {
                advancePastUnavailableTrack(failedTitle: track.title, startPaused: startPaused, attemptsLeft: attemptsLeft - 1)
            }
            return
        }

        if let prev = previousActiveTrack, previousEntryId != activeEntryId, previousElapsedTime > 10 {
            history.insert(prev, at: 0)
            if history.count > 100 { history.removeLast() }
            if let tid = prev.raw.id {
                onTrackFinishedListening?(tid, previousElapsedTime, signalPath.verification.isBitPerfect)
            }
        }

        clearABLoop(silent: true)

        do {
            let decoder = try AVAudioFileDecoder(fileURL: fileURL)
            generationToken &+= 1
            let token = generationToken

            // Stop active/inactive player nodes without tearing down AVAudioEngine if sample rate & channels match
            if isDualDeckCrossfading {
                cancelDualDeckCrossfade()
            }
            primaryPlayerNode.stop()
            secondaryPlayerNode.stop()
            isPrimaryDeckActive = true
            primaryPlayerNode.volume = 1.0
            secondaryPlayerNode.volume = 0.0

            let format = decoder.processingFormat
            let needsFormatReconfiguration = !formatsMatch(currentGraphFormat, format)

            let session = AVAudioSession.sharedInstance()
            if needsFormatReconfiguration || !engine.isRunning {
                try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
                try session.setPreferredSampleRate(decoder.sampleRate)
                try session.setPreferredIOBufferDuration(preferredBufferMilliseconds / 1000.0)
            }
            if !startPaused && !engine.isRunning {
                try session.setActive(true)
            }

            ensureGraphConnected(for: format)

            self.activeDecoder = decoder
            self.nextGaplessDecoder = nil
            self.isNextTrackPreScheduled = false
            self.crossfadeTriggerLock = false
            self.currentTrack = track
            self.currentIndex = index
            self.baseSeekFrame = 0
            self.currentTime = 0
            self.duration = decoder.durationSeconds
            self.scheduledChunkCount = 0
            self.playbackErrorBanner = nil
            self.trackStartFadeRemaining = 0.0
            self.currentArtworkImage = ArtworkCache.shared.cachedImage(forKey: track.artworkKey, fullResolution: true)
                ?? ArtworkCache.shared.cachedImage(forKey: track.artworkKey, fullResolution: false)

            if !startPaused {
                if !engine.isRunning {
                    try session.setActive(true)
                    try engine.start()
                }
                // Decode & schedule ONLY 1 micro-chunk synchronously so audio and UI respond in <2ms
                scheduleChunksIfNeeded(token: token, fastStart: true)
                activePlayerNode.play()
                isPlaying = true
            } else {
                // Keep AVAudioSession inactive on silent launch restoration so we never
                // interrupt other audio apps until the user explicitly taps Play.
                isPlaying = false
            }

            onTrackChanged?(track)
            saveQueueState()

            let upcomingArtworkKey: String? = {
                if let nextIdx = nextTrackIndex(), nextIdx < queue.count {
                    return queue[nextIdx].artworkKey
                }
                return nil
            }()

            Task { @MainActor [weak self] in
                guard let self, self.generationToken == token else { return }
                if !startPaused {
                    self.scheduleChunksIfNeeded(token: token, fastStart: false)
                }
                self.applyDSPAndRefreshSignalPath()
                self.updateNowPlayingInfo()
                let fullArt = await ArtworkCache.shared.image(forKey: track.artworkKey, fullResolution: true)
                if self.generationToken == token {
                    self.currentArtworkImage = fullArt
                    self.updateNowPlayingInfo()
                }
                if let upcomingArtworkKey {
                    _ = await ArtworkCache.shared.image(forKey: upcomingArtworkKey, fullResolution: true)
                }
            }
        } catch {
            AppLogger.audio.error("Failed to open/play \(fileURL.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            playbackErrorBanner = "Cannot play \"\(track.title)\": \(error.localizedDescription)"
            isPlaying = false
            if !startPaused && attemptsLeft > 0 {
                advancePastUnavailableTrack(failedTitle: track.title, startPaused: startPaused, attemptsLeft: attemptsLeft - 1)
            }
        }
    }

    private func advancePastUnavailableTrack(failedTitle: String, startPaused: Bool, attemptsLeft: Int) {
        let outcome = queueController.advanceToNext(isManualSkip: true)
        syncObservableQueueState()
        if case .playTrack(let nextIdx, _, _) = outcome {
            onQueueToast?("Skipped unavailable: \(failedTitle)", "exclamationmark.triangle")
            startTrack(at: nextIdx, startPaused: startPaused, skipAttemptsRemaining: attemptsLeft)
        }
    }

    private func scheduleChunksIfNeeded(token: UInt64, fastStart: Bool = false) {
        guard token == generationToken, let decoder = activeDecoder else { return }
        let standardChunkFrames = AVAudioFrameCount(max(4096, Int(decoder.sampleRate * chunkDurationSeconds)))
        let fastChunkFrames = AVAudioFrameCount(max(1024, Int(decoder.sampleRate * 0.12)))
        let targetNode = activePlayerNode
        // When fastStart is true, decode & schedule at most 1 micro-chunk (0.12s) synchronously on the tap path
        let targetChunkLimit = fastStart ? min(maxScheduledChunks, scheduledChunkCount + 1) : maxScheduledChunks

        while scheduledChunkCount < targetChunkLimit {
            do {
                let framesToRead = (fastStart && scheduledChunkCount == 0) ? fastChunkFrames : standardChunkFrames
                if let buffer = try decoder.readChunk(frameCount: framesToRead) {
                    scheduledChunkCount += 1
                    targetNode.scheduleBuffer(buffer) { [weak self] in
                        Task { @MainActor [weak self] in
                            guard let self, self.generationToken == token else { return }
                            self.scheduledChunkCount = max(0, self.scheduledChunkCount - 1)
                            self.scheduleChunksIfNeeded(token: token, fastStart: false)
                            self.checkEndOfTrackIfNeeded(token: token)
                        }
                    }
                } else {
                    if gaplessEnabled && !crossfadeEnabled && !isNextTrackPreScheduled && repeatMode != .one && sleepTimerOption != .endOfTrack {
                        prepareGaplessNextIfPossible(token: token)
                    }
                    break
                }
            } catch {
                AppLogger.audio.error("Chunk read error: \(error.localizedDescription, privacy: .public)")
                break
            }
        }
    }

    // MARK: - Dual-Deck Overlap Crossfade Scheduling

    private func beginDualDeckCrossfadeIfPossible() {
        guard !isDualDeckCrossfading,
              !bitPerfectMode,
              crossfadeEnabled,
              repeatMode != .one,
              sleepTimerOption != .endOfTrack,
              let nextIdx = nextTrackIndex(),
              let currentDecoder = activeDecoder else {
            return
        }

        let nextTrack = queue[nextIdx]
        guard nextTrack.isSupported,
              let nextURL = onResolveTrackURL?(nextTrack.raw) ?? fallbackURL(for: nextTrack.raw),
              let nextDecoder = try? AVAudioFileDecoder(fileURL: nextURL),
              formatsMatch(currentDecoder.processingFormat, nextDecoder.processingFormat) else {
            return
        }

        isDualDeckCrossfading = true
        crossfadeNextDecoder = nextDecoder
        crossfadeNextIndex = nextIdx
        crossfadeScheduledChunkCount = 0

        let incomingDeck = inactivePlayerNode
        incomingDeck.stop()
        incomingDeck.volume = 0.0
        incomingDeck.pan = bitPerfectMode ? 0.0 : stereoBalance

        scheduleCrossfadeIncomingChunksIfNeeded(token: generationToken, fastStart: true)
        if engine.isRunning && isPlaying {
            incomingDeck.play()
        }
    }

    private func scheduleCrossfadeIncomingChunksIfNeeded(token: UInt64, fastStart: Bool = false) {
        guard token == generationToken,
              isDualDeckCrossfading,
              let nextDecoder = crossfadeNextDecoder else { return }

        let standardChunkFrames = AVAudioFrameCount(max(4096, Int(nextDecoder.sampleRate * chunkDurationSeconds)))
        let fastChunkFrames = AVAudioFrameCount(max(2048, Int(nextDecoder.sampleRate * initialMicroChunkSeconds)))
        let incomingDeck = inactivePlayerNode

        while crossfadeScheduledChunkCount < maxScheduledChunks {
            do {
                let framesToRead = (fastStart && crossfadeScheduledChunkCount == 0) ? fastChunkFrames : standardChunkFrames
                if let buffer = try nextDecoder.readChunk(frameCount: framesToRead) {
                    crossfadeScheduledChunkCount += 1
                    incomingDeck.scheduleBuffer(buffer) { [weak self] in
                        Task { @MainActor [weak self] in
                            guard let self, self.generationToken == token else { return }
                            if self.isDualDeckCrossfading {
                                self.crossfadeScheduledChunkCount = max(0, self.crossfadeScheduledChunkCount - 1)
                                self.scheduleCrossfadeIncomingChunksIfNeeded(token: token, fastStart: false)
                            } else {
                                // Incoming deck has already been promoted to activePlayerNode
                                self.scheduledChunkCount = max(0, self.scheduledChunkCount - 1)
                                self.scheduleChunksIfNeeded(token: token, fastStart: false)
                                self.checkEndOfTrackIfNeeded(token: token)
                            }
                        }
                    }
                } else {
                    break
                }
            } catch {
                break
            }
        }
    }

    private func completeDualDeckCrossfadeTransition() {
        guard isDualDeckCrossfading,
              let promotedDecoder = crossfadeNextDecoder,
              let nextIdx = crossfadeNextIndex,
              nextIdx < queueController.count else {
            return
        }

        if let finished = currentTrack, let tid = finished.raw.id {
            onTrackFinishedListening?(tid, duration, signalPath.verification.isBitPerfect)
            history.insert(finished, at: 0)
            if history.count > 100 { history.removeLast() }
        }

        let outgoingDeck = activePlayerNode
        outgoingDeck.stop()
        outgoingDeck.volume = 0.0

        // Swap active deck pointer to the already-playing incoming deck
        isPrimaryDeckActive.toggle()
        activePlayerNode.volume = 1.0

        _ = queueController.playEntry(at: nextIdx)
        syncObservableQueueState()
        let nextTrack = queue[nextIdx]
        activeDecoder = promotedDecoder
        scheduledChunkCount = crossfadeScheduledChunkCount
        baseSeekFrame = 0

        isDualDeckCrossfading = false
        crossfadeNextDecoder = nil
        crossfadeNextIndex = nil
        crossfadeScheduledChunkCount = 0
        crossfadeTriggerLock = false
        isNextTrackPreScheduled = false
        nextGaplessDecoder = nil

        duration = promotedDecoder.durationSeconds

        if let nodeTime = activePlayerNode.lastRenderTime,
           let playerTime = activePlayerNode.playerTime(forNodeTime: nodeTime) {
            currentTime = min(duration, max(0, Double(playerTime.sampleTime) / promotedDecoder.sampleRate))
        } else {
            currentTime = 0
        }

        clearABLoop(silent: true)
        applyDSPAndRefreshSignalPath()
        scheduleChunksIfNeeded(token: generationToken, fastStart: false)
        saveQueueState()
        onTrackChanged?(nextTrack)

        Task {
            self.currentArtworkImage = await ArtworkCache.shared.image(forKey: nextTrack.artworkKey, fullResolution: true)
            self.updateNowPlayingInfo()
        }
        updateNowPlayingInfo()
    }

    private func prepareGaplessNextIfPossible(token: UInt64) {
        guard let nextIdx = nextTrackIndex(),
              let currentDecoder = activeDecoder else { return }
        let nextTrack = queue[nextIdx]
        guard nextTrack.isSupported,
              let nextURL = onResolveTrackURL?(nextTrack.raw) ?? fallbackURL(for: nextTrack.raw),
              let nextDecoder = try? AVAudioFileDecoder(fileURL: nextURL) else {
            return
        }

        guard formatsMatch(currentDecoder.processingFormat, nextDecoder.processingFormat) else {
            return
        }

        isNextTrackPreScheduled = true
        nextGaplessDecoder = nextDecoder
        let chunkFrames = AVAudioFrameCount(max(4096, Int(nextDecoder.sampleRate * chunkDurationSeconds)))
        let targetNode = activePlayerNode
        if let firstNextBuffer = try? nextDecoder.readChunk(frameCount: chunkFrames) {
            scheduledChunkCount += 1
            targetNode.scheduleBuffer(firstNextBuffer) { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.generationToken == token else { return }
                    self.scheduledChunkCount = max(0, self.scheduledChunkCount - 1)
                }
            }
        }
    }

    private func checkEndOfTrackIfNeeded(token: UInt64) {
        guard token == generationToken else { return }
        if scheduledChunkCount == 0 {
            handleTrackCompletion()
        } else if isNextTrackPreScheduled,
                  let decoder = activeDecoder,
                  decoder.currentFrame >= decoder.totalFrames,
                  currentTime >= max(0, duration - 0.08) {
            handleTrackCompletion()
        }
    }

    private func handleTrackCompletion() {
        if isDualDeckCrossfading {
            completeDualDeckCrossfadeTransition()
            return
        }

        if let finished = currentTrack, let tid = finished.raw.id {
            onTrackFinishedListening?(tid, duration, signalPath.verification.isBitPerfect)
            history.insert(finished, at: 0)
            if history.count > 100 { history.removeLast() }
        }

        if sleepTimerOption == .endOfTrack {
            sleepTimerOption = .off
            sleepTimerRemainingSeconds = nil
            pause()
            return
        }

        if isNextTrackPreScheduled,
           let promotedDecoder = nextGaplessDecoder,
           let nextIdx = nextTrackIndex(),
           nextIdx < queueController.count {
            let previousTotalFrames = activeDecoder?.totalFrames ?? 0
            _ = queueController.playEntry(at: nextIdx)
            syncObservableQueueState()
            let nextTrack = queue[nextIdx]
            activeDecoder = promotedDecoder
            nextGaplessDecoder = nil
            isNextTrackPreScheduled = false
            crossfadeTriggerLock = false
            // activePlayerNode.sampleTime continues monotonically across gapless buffers; subtracting the
            // finished track's totalFrames aligns (baseSeekFrame + playerTime.sampleTime) == 0 at frame 0 of the next track.
            baseSeekFrame -= previousTotalFrames
            currentTime = 0
            duration = promotedDecoder.durationSeconds
            clearABLoop(silent: true)
            applyDSPAndRefreshSignalPath()
            scheduleChunksIfNeeded(token: generationToken, fastStart: false)
            saveQueueState()
            onTrackChanged?(nextTrack)
            Task {
                self.currentArtworkImage = await ArtworkCache.shared.image(forKey: nextTrack.artworkKey, fullResolution: true)
                self.updateNowPlayingInfo()
            }
            return
        }

        let outcome = queueController.advanceToNext(isManualSkip: false)
        syncObservableQueueState()

        switch outcome {
        case .replayCurrent:
            seek(to: 0)
            if !isPlaying { resume() }
        case .playTrack(let nextIdx, _, _):
            startTrack(at: nextIdx, startPaused: false)
        case .stopAtEndOfQueue:
            isPlaying = false
            currentTime = duration
            currentAudioLevel = 0
            currentPeakLevel = 0
            currentLeftLevel = 0
            currentRightLevel = 0
            updateNowPlayingInfo()
        }
    }

    private func nextTrackIndex() -> Int? {
        queueController.peekNextScheduledIndex()
    }

    private func resolveReplayGainDb(for track: EffectiveTrack?) -> Double? {
        guard let track else { return nil }
        switch replayGainMode {
        case .track:
            return track.replayGainTrackDb ?? track.replayGainAlbumDb
        case .album:
            return track.replayGainAlbumDb ?? track.replayGainTrackDb
        case .smart:
            // Use Album Gain when playing consecutive tracks from the same album
            if let nextIdx = nextTrackIndex(),
               nextIdx != currentIndex,
               nextIdx < queue.count,
               queue[nextIdx].album == track.album {
                return track.replayGainAlbumDb ?? track.replayGainTrackDb
            }
            if currentIndex > 0,
               currentIndex - 1 < queue.count,
               queue[currentIndex - 1].album == track.album {
                return track.replayGainAlbumDb ?? track.replayGainTrackDb
            }
            return track.replayGainTrackDb ?? track.replayGainAlbumDb
        }
    }

    private func applyDSPAndRefreshSignalPath() {
        if bitPerfectMode {
            nominalMixerVolume = 1.0
            appliedReplayGainDb = 0.0
            engine.mainMixerNode.outputVolume = 1.0
            primaryPlayerNode.pan = 0.0
            secondaryPlayerNode.pan = 0.0
            for band in eqNode.bands {
                band.gain = 0.0
                band.bypass = true
            }
            eqNode.globalGain = 0.0
            eqNode.bypass = true
        } else {
            if replayGainEnabled, let rgDb = resolveReplayGainDb(for: currentTrack) {
                appliedReplayGainDb = Float(rgDb)
                let linear = pow(10.0, Float(rgDb) / 20.0)
                nominalMixerVolume = min(1.0, max(0.1, linear))
            } else {
                appliedReplayGainDb = 0.0
                nominalMixerVolume = 1.0
            }
            engine.mainMixerNode.outputVolume = nominalMixerVolume
            primaryPlayerNode.pan = stereoBalance
            secondaryPlayerNode.pan = stereoBalance

            let gains = activeEQGainsDb
            var maxPositiveBoost: Float = 0.0
            for (idx, band) in eqNode.bands.enumerated() where idx < gains.count {
                let g = eqEnabled ? gains[idx] : 0.0
                band.gain = g
                band.bypass = !eqEnabled
                if g > maxPositiveBoost {
                    maxPositiveBoost = g
                }
            }
            // Anti-clipping headroom protection when positive EQ bands are boosted
            let antiClipAttenuation: Float = (eqEnabled && preampGainDb >= 0 && maxPositiveBoost > 2.0)
                ? -(maxPositiveBoost - 2.0) * 0.35
                : 0.0
            eqNode.globalGain = eqEnabled ? max(-12.0, min(6.0, preampGainDb + antiClipAttenuation)) : 0.0
            eqNode.bypass = !eqEnabled
        }
        refreshSignalPath()
    }

    func refreshSignalPath() {
        let session = AVAudioSession.sharedInstance()
        self.outputLatency = session.outputLatency
        self.signalPath = SignalPathSnapshot.evaluate(
            track: currentTrack,
            sessionSampleRate: session.sampleRate,
            outputLatency: session.outputLatency,
            ioBufferDuration: session.ioBufferDuration,
            currentRoute: session.currentRoute,
            mixerVolume: nominalMixerVolume,
            preampGainDb: preampGainDb,
            appliedReplayGainDb: appliedReplayGainDb,
            stereoBalance: bitPerfectMode ? 0.0 : stereoBalance,
            bitPerfectModeEnabled: bitPerfectMode,
            replayGainEnabled: replayGainEnabled,
            eqEnabled: eqEnabled,
            eqPresetName: eqPreset.rawValue,
            crossfadeEnabled: crossfadeEnabled,
            gaplessEnabled: gaplessEnabled
        )
    }

    // MARK: - 30Hz Sample-Accurate Position Polling, Dual-Deck Crossfade & Sleep Timer Tick

    private func startPositionTimer() {
        positionTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tickTimer()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        positionTimer = timer
    }

    private func tickTimer() {
        let dt = 1.0 / 30.0

        // 1. Sleep timer countdown with gentle 5-second volume fade-out
        if let rem = sleepTimerRemainingSeconds, isPlaying {
            let nextRem = rem - dt
            if nextRem <= 0 {
                sleepTimerRemainingSeconds = nil
                sleepTimerOption = .off
                pause()
                engine.mainMixerNode.outputVolume = nominalMixerVolume
                return
            } else {
                sleepTimerRemainingSeconds = nextRem
                if nextRem < 5.0 && !bitPerfectMode {
                    let fadeRatio = Float(max(0.05, nextRem / 5.0))
                    engine.mainMixerNode.outputVolume = nominalMixerVolume * fadeRatio
                }
            }
        }

        let currentNode = activePlayerNode
        guard isPlaying,
              let decoder = activeDecoder,
              let nodeTime = currentNode.lastRenderTime,
              let playerTime = currentNode.playerTime(forNodeTime: nodeTime) else {
            if !isPlaying && (currentAudioLevel > 0.001 || currentPeakLevel > 0.001) {
                currentAudioLevel = currentAudioLevel > 0.005 ? currentAudioLevel * 0.72 : 0.0
                currentPeakLevel = currentPeakLevel > 0.005 ? currentPeakLevel * 0.72 : 0.0
                currentLeftLevel = currentLeftLevel > 0.005 ? currentLeftLevel * 0.72 : 0.0
                currentRightLevel = currentRightLevel > 0.005 ? currentRightLevel * 0.72 : 0.0
            }
            return
        }

        // 2. Smooth stereo & master audio level metering with deadband to avoid redundant UI invalidations
        let activeMeterDecoder = isDualDeckCrossfading ? (crossfadeNextDecoder ?? decoder) : decoder
        let nextRMS = currentAudioLevel * 0.78 + activeMeterDecoder.lastChunkRMSLevel * 0.22
        let nextPeak = currentPeakLevel * 0.76 + activeMeterDecoder.lastChunkPeakLevel * 0.24
        let nextLeft = currentLeftLevel * 0.78 + activeMeterDecoder.lastChunkLeftRMS * 0.22
        let nextRight = currentRightLevel * 0.78 + activeMeterDecoder.lastChunkRightRMS * 0.22

        if abs(nextRMS - currentAudioLevel) > 0.003 { currentAudioLevel = nextRMS }
        if abs(nextPeak - currentPeakLevel) > 0.003 { currentPeakLevel = nextPeak }
        if abs(nextLeft - currentLeftLevel) > 0.003 { currentLeftLevel = nextLeft }
        if abs(nextRight - currentRightLevel) > 0.003 { currentRightLevel = nextRight }

        // 3. Track-start fallback crossfade fade-in envelope (only when sample rates differed across tracks)
        if trackStartFadeRemaining > 0 && !bitPerfectMode {
            trackStartFadeRemaining = max(0, trackStartFadeRemaining - dt)
            let totalFadeIn = max(0.5, min(2.2, crossfadeSeconds * 0.5))
            let progress = Float(1.0 - (trackStartFadeRemaining / totalFadeIn))
            engine.mainMixerNode.outputVolume = nominalMixerVolume * min(1.0, max(0.15, progress))
        }

        // 4. Sample-accurate timestamp update & A–B section loop check
        let currentSample = baseSeekFrame + playerTime.sampleTime
        let seconds = Double(max(0, currentSample)) / decoder.sampleRate
        if seconds.isFinite {
            let clampedTime = min(duration, max(0, seconds))
            if abs(clampedTime - currentTime) >= 0.015 {
                currentTime = clampedTime
            }

            if let loopStart = abLoopStart,
               let loopEnd = abLoopEnd,
               loopEnd > loopStart + 0.4,
               clampedTime >= loopEnd {
                seek(to: loopStart)
                return
            }

            let secInt = Int(clampedTime)
            if secInt != lastSavedSecond && secInt % 5 == 0 {
                lastSavedSecond = secInt
                saveQueueState()
            }

            tickLockScreenAnimatedArtwork(dt: dt)

            // 5. True Dual-Deck Equal-Power Overlap Crossfade (or fallback fade when sample rates differ)
            if !bitPerfectMode && crossfadeEnabled && duration > crossfadeSeconds * 2.0 {
                let remaining = duration - clampedTime
                if remaining <= crossfadeSeconds && remaining > 0.06 {
                    if !isDualDeckCrossfading && !crossfadeTriggerLock {
                        beginDualDeckCrossfadeIfPossible()
                    }
                    let progress = Float(max(0.0, min(1.0, 1.0 - (remaining / crossfadeSeconds))))
                    if isDualDeckCrossfading {
                        // Equal-power sine/cosine overlap curve between outgoing and incoming decks
                        activePlayerNode.volume = cos(progress * .pi * 0.5)
                        inactivePlayerNode.volume = sin(progress * .pi * 0.5)
                    } else {
                        let fadeOutRatio = Float(max(0.08, remaining / crossfadeSeconds))
                        engine.mainMixerNode.outputVolume = nominalMixerVolume * fadeOutRatio
                    }
                } else if remaining <= 0.06 && !crossfadeTriggerLock && nextTrackIndex() != nil {
                    crossfadeTriggerLock = true
                    if isDualDeckCrossfading {
                        completeDualDeckCrossfadeTransition()
                    } else {
                        engine.mainMixerNode.outputVolume = nominalMixerVolume
                        handleTrackCompletion()
                    }
                }
            }
        }
    }

    // MARK: - Lock Screen & Control Center

    private func setupRemoteCommandCenter() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.resume() }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause() }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayPause() }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.skipToNext() }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.skipToPrevious() }
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor [weak self] in
                self?.seek(to: posEvent.positionTime)
            }
            return .success
        }

        center.changeShuffleModeCommand.isEnabled = true
        center.changeShuffleModeCommand.addTarget { [weak self] event in
            guard let shuffleEvent = event as? MPChangeShuffleModeCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                let shouldShuffle = (shuffleEvent.shuffleType != .off)
                if self.isShuffleEnabled != shouldShuffle {
                    self.toggleShuffle()
                }
            }
            return .success
        }

        center.changeRepeatModeCommand.isEnabled = true
        center.changeRepeatModeCommand.addTarget { [weak self] event in
            guard let repeatEvent = event as? MPChangeRepeatModeCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch repeatEvent.repeatType {
                case .off: self.repeatMode = .off
                case .one: self.repeatMode = .one
                case .all: self.repeatMode = .all
                @unknown default: self.repeatMode = .off
                }
            }
            return .success
        }

        let initialSkipSeconds = max(5.0, Double(UserDefaults.standard.integer(forKey: "auric.skipIntervalSeconds") == 0 ? 15 : UserDefaults.standard.integer(forKey: "auric.skipIntervalSeconds")))
        center.skipForwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: initialSkipSeconds)]
        center.skipForwardCommand.addTarget { [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? initialSkipSeconds
            Task { @MainActor [weak self] in
                self?.seekRelative(by: interval)
            }
            return .success
        }

        center.skipBackwardCommand.isEnabled = true
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: initialSkipSeconds)]
        center.skipBackwardCommand.addTarget { [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? initialSkipSeconds
            Task { @MainActor [weak self] in
                self?.seekRelative(by: -interval)
            }
            return .success
        }
    }

    func updateSkipIntervalSeconds(_ seconds: Double) {
        let clamped = max(5.0, min(60.0, seconds))
        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: clamped)]
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: clamped)]
    }

    // MARK: - Lock Screen Animated Artwork & MPNowPlayingInfoCenter Sync

    private var lockScreenArtworkTask: Task<Void, Never>?
    private var lockScreenAnimatedFrames: [UIImage] = []
    private var lockScreenFrameIndex: Int = 0
    private var lockScreenFrameTickAccum: Double = 0
    private var lockScreenResolvedTrackId: Int64?

    /// Updates Lock Screen artwork with either the active animated frame or the high-resolution static fallback
    /// using public `MPNowPlayingInfoCenter` and `MPMediaItemArtwork` APIs without touching private APIs or the audio session.
    func updateNowPlayingInfo(overrideArtwork: UIImage? = nil) {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            stopLockScreenAnimatedArtworkSession()
            return
        }

        if lockScreenResolvedTrackId != track.id {
            lockScreenResolvedTrackId = track.id
            prepareLockScreenAnimatedArtworkIfEnabled(for: track)
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPMediaItemPropertyAlbumArtist: track.albumArtist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: max(0, currentIndex),
            MPNowPlayingInfoPropertyPlaybackQueueCount: queue.count,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]

        if let trackNum = track.trackNumber {
            info[MPMediaItemPropertyAlbumTrackNumber] = trackNum
        }

        let effectiveArtwork = overrideArtwork
            ?? (isPlaying && !lockScreenAnimatedFrames.isEmpty
                ? lockScreenAnimatedFrames[lockScreenFrameIndex % lockScreenAnimatedFrames.count]
                : currentArtworkImage)
            ?? currentArtworkImage

        if let image = effectiveArtwork {
            let bounds = CGSize(
                width: max(600, image.size.width),
                height: max(600, image.size.height)
            )
            let artwork = MPMediaItemArtwork(boundsSize: bounds) { _ in image }
            info[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func stopLockScreenAnimatedArtworkSession() {
        lockScreenArtworkTask?.cancel()
        lockScreenArtworkTask = nil
        lockScreenAnimatedFrames.removeAll()
        lockScreenFrameIndex = 0
        lockScreenFrameTickAccum = 0
        lockScreenResolvedTrackId = nil
    }

    private func prepareLockScreenAnimatedArtworkIfEnabled(for track: EffectiveTrack) {
        lockScreenArtworkTask?.cancel()
        lockScreenAnimatedFrames.removeAll()
        lockScreenFrameIndex = 0
        lockScreenFrameTickAccum = 0

        let defaults = UserDefaults.standard
        let animEnabled = defaults.object(forKey: "auric.animatedArtworkEnabled") == nil ? true : defaults.bool(forKey: "auric.animatedArtworkEnabled")
        let lockAnimEnabled = defaults.object(forKey: "auric.lockScreenAnimatedArtworkEnabled") == nil ? true : defaults.bool(forKey: "auric.lockScreenAnimatedArtworkEnabled")
        let sourceModeRaw = defaults.string(forKey: "auric.animatedArtworkSourceMode") ?? AnimatedArtworkSourceMode.all.rawValue

        guard animEnabled,
              lockAnimEnabled,
              sourceModeRaw != AnimatedArtworkSourceMode.off.rawValue,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            return
        }

        let trackId = track.id
        let artist = track.albumArtist.isEmpty ? track.artist : track.albumArtist
        let album = track.album
        let title = track.title
        let resolvedAudioURL = onResolveTrackURL?(track.raw) ?? fallbackURL(for: track.raw)

        lockScreenArtworkTask = Task.detached(priority: .utility) { [weak self] in
            var candidateAsset: AnimatedArtworkAsset? = nil

            // 1. Check local folder motion artwork first
            if let sidecar = AnimatedArtworkLocator.findSidecarAsset(
                audioFileURL: resolvedAudioURL,
                albumTitle: album,
                albumFolderPath: nil
            ) {
                candidateAsset = sidecar
            } else if sourceModeRaw == AnimatedArtworkSourceMode.all.rawValue {
                // 2. Check Apple Music animated HLS stream (square 1:1 variant for Lock Screen)
                if let remoteStream = await AnimatedArtworkService.shared.resolveAnimatedStream(
                    artist: artist,
                    album: album,
                    trackTitle: title,
                    preferTall: false
                ) {
                    candidateAsset = .remoteHLS(remoteStream.url, isTall: remoteStream.isTall)
                }
            }

            guard !Task.isCancelled, let candidateAsset else { return }
            let frames = await Self.extractLockScreenKeyframes(from: candidateAsset)
            guard !Task.isCancelled, !frames.isEmpty else { return }

            await MainActor.run { [weak self] in
                guard let self, self.currentTrack?.id == trackId else { return }
                self.lockScreenAnimatedFrames = frames
                self.lockScreenFrameIndex = 0
                self.updateNowPlayingInfo()
            }
        }
    }

    /// Advances Lock Screen animated artwork frames when playing without disturbing audio buffers.
    fileprivate func tickLockScreenAnimatedArtwork(dt: Double) {
        guard isPlaying,
              !lockScreenAnimatedFrames.isEmpty,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            return
        }
        lockScreenFrameTickAccum += dt
        // Cycle keyframes smoothly every 0.85s so MPNowPlayingInfoCenter stays responsive and battery-friendly
        if lockScreenFrameTickAccum >= 0.85 {
            lockScreenFrameTickAccum = 0
            lockScreenFrameIndex = (lockScreenFrameIndex + 1) % lockScreenAnimatedFrames.count
            let frame = lockScreenAnimatedFrames[lockScreenFrameIndex]
            updateNowPlayingInfo(overrideArtwork: frame)
        }
    }

    private nonisolated static func extractLockScreenKeyframes(from asset: AnimatedArtworkAsset) async -> [UIImage] {
        switch asset {
        case .animatedImage(let url):
            guard let data = try? Data(contentsOf: url),
                  let source = CGImageSourceCreateWithData(data as CFData, nil) else {
                return []
            }
            let total = CGImageSourceGetCount(source)
            guard total > 1 else { return [] }
            let step = max(1, total / 8)
            var frames: [UIImage] = []
            for idx in stride(from: 0, to: total, by: step) {
                if let cg = CGImageSourceCreateImageAtIndex(source, idx, nil) {
                    frames.append(UIImage(cgImage: cg))
                    if frames.count >= 8 { break }
                }
            }
            return frames

        case .video(let url), .remoteHLS(let url, _):
            let avAsset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: avAsset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 720, height: 720)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)

            let loadedDuration: CMTime? = try? await avAsset.load(.duration)
            let durationSeconds: Double = loadedDuration?.seconds ?? 6.0
            let validSpan = (durationSeconds.isFinite && durationSeconds > 1.2) ? min(durationSeconds, 10.0) : 6.0
            let sampleCount = 6
            var extracted: [UIImage] = []

            for i in 0 ..< sampleCount {
                if Task.isCancelled { break }
                let t = CMTime(seconds: (Double(i) / Double(sampleCount)) * validSpan, preferredTimescale: 600)
                if let (cgImage, _) = try? await generator.image(at: t) {
                    extracted.append(UIImage(cgImage: cgImage))
                }
            }
            return extracted
        }
    }

    // MARK: - Audio Session & Hardware DAC Hot-Plug Notifications

    private func setupNotifications() {
        let nc = NotificationCenter.default
        nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let typeVal = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsVal = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleInterruption(typeValue: typeVal, optionsValue: optionsVal)
            }
        }

        nc.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let reasonVal = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleRouteChange(reasonValue: reasonVal)
            }
        }

        nc.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleMediaServicesReset()
            }
        }

        nc.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleEngineConfigurationChange()
            }
        }
    }

    private func handleInterruption(typeValue: UInt?, optionsValue: UInt?) {
        guard let typeValue,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            pause()
        case .ended:
            if let optionsValue {
                let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                if options.contains(.shouldResume) {
                    resume()
                }
            }
        @unknown default:
            break
        }
    }

    private func handleRouteChange(reasonValue: UInt?) {
        if let reasonValue,
           let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) {
            if reason == .oldDeviceUnavailable {
                pause()
            } else if reason == .newDeviceAvailable, let sr = activeDecoder?.sampleRate {
                try? AVAudioSession.sharedInstance().setPreferredSampleRate(sr)
                try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(preferredBufferMilliseconds / 1000.0)
            }
        }
        refreshSignalPath()
    }

    private func handleEngineConfigurationChange() {
        // Triggered when an external USB-C DAC or Lightning audio interface changes hardware format
        currentGraphFormat = nil
        if let decoder = activeDecoder {
            if let sr = activeDecoder?.sampleRate {
                try? AVAudioSession.sharedInstance().setPreferredSampleRate(sr)
            }
            ensureGraphConnected(for: decoder.processingFormat)
            if isPlaying {
                let resumeTime = currentTime
                seek(to: resumeTime)
            }
        }
        refreshSignalPath()
    }

    private func handleMediaServicesReset() {
        currentGraphFormat = nil
        configureEQBands()
        applyDSPAndRefreshSignalPath()
        if currentIndex >= 0 && currentIndex < queue.count {
            let savedTime = currentTime
            let wasPlaying = isPlaying
            startTrack(at: currentIndex, startPaused: !wasPlaying)
            if savedTime > 0.5 {
                seek(to: savedTime)
            }
        }
    }

    private func fallbackURL(for track: TrackRecord) -> URL? {
        let url = URL(fileURLWithPath: track.absolutePathBookmarkHint)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

