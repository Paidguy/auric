import AVFoundation
import Foundation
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

struct PersistedQueueState: Codable {
    var trackIds: [Int64]
    var currentIndex: Int
    var elapsedSeconds: Double
    var isShuffleEnabled: Bool
    var repeatMode: RepeatMode
}

@Observable
@MainActor
final class AudioPlayerEngine {
    // MARK: - Observable Playback State
    var currentTrack: EffectiveTrack?
    var queue: [EffectiveTrack] = []
    var currentIndex: Int = -1
    var history: [EffectiveTrack] = []

    var isPlaying: Bool = false
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var outputLatency: TimeInterval = 0
    var currentAudioLevel: Float = 0.0
    var currentPeakLevel: Float = 0.0

    var isShuffleEnabled: Bool = false {
        didSet {
            MPRemoteCommandCenter.shared().changeShuffleModeCommand.currentShuffleType = isShuffleEnabled ? .items : .off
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
            applyDSPAndRefreshSignalPath()
        }
    }
    var gaplessEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(gaplessEnabled, forKey: "auric.gaplessEnabled")
        }
    }
    var replayGainEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(replayGainEnabled, forKey: "auric.replayGainEnabled")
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

    // MARK: - Private Audio Graph & Decoder State
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 6)

    private var activeDecoder: AudioDecoder?
    private var nextGaplessDecoder: AudioDecoder?
    private var isNextTrackPreScheduled = false
    private var unshuffledQueue: [EffectiveTrack] = []

    private var baseSeekFrame: AVAudioFramePosition = 0
    private var scheduledChunkCount: Int = 0
    private var generationToken: UInt64 = 0
    private var positionTimer: Timer?
    private var currentArtworkImage: UIImage?
    private var lastSavedSecond: Int = -1
    private var nominalMixerVolume: Float = 1.0
    private var crossfadeTriggerLock: Bool = false
    private var trackStartFadeRemaining: Double = 0.0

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
        self.crossfadeEnabled = defaults.bool(forKey: "auric.crossfadeEnabled")
        if defaults.object(forKey: "auric.crossfadeSeconds") != nil {
            self.crossfadeSeconds = max(1.0, min(12.0, defaults.double(forKey: "auric.crossfadeSeconds")))
        }
        if defaults.object(forKey: "auric.preferredBufferMs") != nil {
            self.preferredBufferMilliseconds = max(10.0, min(100.0, defaults.double(forKey: "auric.preferredBufferMs")))
        }

        engine.attach(playerNode)
        engine.attach(eqNode)
        configureEQBands()
        setupNotifications()
        setupRemoteCommandCenter()
        startPositionTimer()
        refreshSignalPath()
    }

    private func configureEQBands() {
        let frequencies: [Float] = [60, 230, 910, 3600, 10000, 16000]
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

    // MARK: - Queue Persistence & Restoration

    func restorePersistedQueue(from availableTracks: [EffectiveTrack]) {
        guard currentTrack == nil,
              let data = UserDefaults.standard.data(forKey: Self.persistedQueueKey),
              let state = try? JSONDecoder().decode(PersistedQueueState.self, from: data) else {
            return
        }

        let trackMap = Dictionary(uniqueKeysWithValues: availableTracks.map { ($0.id, $0) })
        let restoredTracks = state.trackIds.compactMap { trackMap[$0] }.filter { $0.isSupported }
        guard !restoredTracks.isEmpty else { return }

        self.queue = restoredTracks
        self.isShuffleEnabled = state.isShuffleEnabled
        self.repeatMode = state.repeatMode
        let clampedIdx = max(0, min(state.currentIndex, restoredTracks.count - 1))
        startTrack(at: clampedIdx, startPaused: true)
        if state.elapsedSeconds > 1.0 {
            seek(to: state.elapsedSeconds)
        }
    }

    func saveQueueState() {
        let ids = queue.map { $0.id }
        let state = PersistedQueueState(
            trackIds: ids,
            currentIndex: currentIndex,
            elapsedSeconds: currentTime,
            isShuffleEnabled: isShuffleEnabled,
            repeatMode: repeatMode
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

    // MARK: - Queue Manipulation (Play Next, Add, Reorder, Remove, Clear)

    func play(track: EffectiveTrack, inQueue tracks: [EffectiveTrack]? = nil) {
        if let tracks, !tracks.isEmpty {
            let supported = tracks.filter { $0.isSupported }
            self.unshuffledQueue = supported
            if isShuffleEnabled {
                var others = supported.filter { $0.id != track.id }
                others.shuffle()
                self.queue = [track] + others
                self.currentIndex = 0
            } else {
                self.queue = supported
                self.currentIndex = self.queue.firstIndex(where: { $0.id == track.id }) ?? 0
            }
        } else if let idx = queue.firstIndex(where: { $0.id == track.id }) {
            self.currentIndex = idx
        } else {
            self.unshuffledQueue = [track]
            self.queue = [track]
            self.currentIndex = 0
        }

        startTrack(at: currentIndex, startPaused: false)
    }

    func playShuffled(tracks: [EffectiveTrack]) {
        let supported = tracks.filter { $0.isSupported }
        guard !supported.isEmpty else { return }
        self.unshuffledQueue = supported
        var shuffled = supported
        shuffled.shuffle()
        self.isShuffleEnabled = true
        self.queue = shuffled
        self.currentIndex = 0
        startTrack(at: 0, startPaused: false)
    }

    func playNext(_ track: EffectiveTrack) {
        guard track.isSupported else {
            playbackErrorBanner = track.unsupportedReason ?? "Unsupported audio format"
            return
        }
        if queue.isEmpty {
            play(track: track)
        } else {
            let insertIdx = min(queue.count, max(0, currentIndex + 1))
            queue.insert(track, at: insertIdx)
            isNextTrackPreScheduled = false
            saveQueueState()
            onQueueToast?("Playing Next", "text.line.first.and.arrowtriangle.forward")
        }
    }

    func addToQueue(_ track: EffectiveTrack) {
        guard track.isSupported else {
            playbackErrorBanner = track.unsupportedReason ?? "Unsupported audio format"
            return
        }
        if queue.isEmpty {
            play(track: track)
        } else {
            queue.append(track)
            saveQueueState()
            onQueueToast?("Playing Later", "text.line.last.and.arrowtriangle.forward")
        }
    }

    func moveQueueItem(from source: IndexSet, to destination: Int) {
        guard !queue.isEmpty else { return }
        let currentId = currentTrack?.id

        var updated = queue
        let movingItems = source.map { updated[$0] }
        for idx in source.sorted(by: >) {
            updated.remove(at: idx)
        }
        let adjustedDest = min(updated.count, max(0, destination - source.filter { $0 < destination }.count))
        updated.insert(contentsOf: movingItems, at: adjustedDest)

        queue = updated
        if let currentId, let newIdx = queue.firstIndex(where: { $0.id == currentId }) {
            currentIndex = newIdx
        }
        isNextTrackPreScheduled = false
        saveQueueState()
    }

    func removeFromQueue(at offsets: IndexSet) {
        guard !queue.isEmpty else { return }
        let removingCurrent = offsets.contains(currentIndex)
        for idx in offsets.sorted(by: >) where idx < queue.count {
            queue.remove(at: idx)
        }

        if queue.isEmpty {
            pause()
            currentTrack = nil
            currentIndex = -1
        } else if removingCurrent {
            let nextIdx = min(currentIndex, queue.count - 1)
            startTrack(at: nextIdx, startPaused: !isPlaying)
        } else if let currentId = currentTrack?.id,
                  let newIdx = queue.firstIndex(where: { $0.id == currentId }) {
            currentIndex = newIdx
        }
        isNextTrackPreScheduled = false
        saveQueueState()
    }

    func clearUpNext() {
        guard let current = currentTrack else {
            queue.removeAll()
            currentIndex = -1
            saveQueueState()
            return
        }
        queue = [current]
        currentIndex = 0
        isNextTrackPreScheduled = false
        saveQueueState()
        onQueueToast?("Queue Cleared", "text.badge.minus")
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
        playerNode.pause()
        isPlaying = false
        updateNowPlayingInfo()
        saveQueueState()
    }

    func resume() {
        guard currentTrack != nil else {
            if !queue.isEmpty {
                startTrack(at: max(0, currentIndex), startPaused: false)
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
                try engine.start()
                if scheduledChunkCount == 0 {
                    scheduleChunksIfNeeded(token: generationToken)
                }
            }
            playerNode.play()
            isPlaying = true
            playbackErrorBanner = nil
            refreshSignalPath()
            updateNowPlayingInfo()
        } catch {
            AppLogger.audio.error("Failed to resume engine: \(error.localizedDescription, privacy: .public)")
            playbackErrorBanner = "Audio engine could not start: \(error.localizedDescription)"
        }
    }

    func skipToNext() {
        guard !queue.isEmpty else { return }
        if currentIndex + 1 < queue.count {
            startTrack(at: currentIndex + 1, startPaused: !isPlaying)
        } else if repeatMode == .all {
            startTrack(at: 0, startPaused: !isPlaying)
        } else {
            pause()
            seek(to: 0)
        }
    }

    func skipToPrevious() {
        if currentTime > 3.5 {
            seek(to: 0)
            return
        }
        if currentIndex - 1 >= 0 {
            startTrack(at: currentIndex - 1, startPaused: !isPlaying)
        } else if repeatMode == .all && !queue.isEmpty {
            startTrack(at: queue.count - 1, startPaused: !isPlaying)
        } else {
            seek(to: 0)
        }
    }

    func seek(to targetSeconds: TimeInterval) {
        guard let decoder = activeDecoder else { return }
        let clampedSeconds = max(0, min(targetSeconds, duration))
        let targetFrame = AVAudioFramePosition((clampedSeconds * decoder.sampleRate).rounded())

        generationToken &+= 1
        let currentToken = generationToken
        let wasPlaying = isPlaying

        playerNode.stop()
        scheduledChunkCount = 0
        isNextTrackPreScheduled = false
        nextGaplessDecoder = nil
        crossfadeTriggerLock = false

        do {
            try decoder.seek(toFrame: targetFrame)
            baseSeekFrame = targetFrame
            currentTime = clampedSeconds
            if wasPlaying || engine.isRunning {
                scheduleChunksIfNeeded(token: currentToken)
            }
            if wasPlaying {
                if !engine.isRunning {
                    try engine.start()
                }
                playerNode.play()
                isPlaying = true
            }
            updateNowPlayingInfo()
            saveQueueState()
        } catch {
            AppLogger.audio.error("Seek failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func seekRelative(by deltaSeconds: TimeInterval) {
        guard duration > 0 else { return }
        seek(to: max(0, min(duration, currentTime + deltaSeconds)))
    }

    func toggleShuffle() {
        isShuffleEnabled.toggle()
        onQueueToast?(isShuffleEnabled ? "Shuffle On" : "Shuffle Off", "shuffle")
        guard queue.count > 1, let current = currentTrack else { return }
        if isShuffleEnabled {
            if unshuffledQueue.isEmpty {
                unshuffledQueue = queue
            }
            var remaining = queue.enumerated().compactMap { idx, item -> EffectiveTrack? in
                idx == currentIndex ? nil : item
            }
            remaining.shuffle()
            queue = [current] + remaining
            currentIndex = 0
        } else if !unshuffledQueue.isEmpty {
            let currentIds = Set(queue.map { $0.id })
            var restored = unshuffledQueue.filter { currentIds.contains($0.id) }
            let restoredIds = Set(restored.map { $0.id })
            let extras = queue.filter { !restoredIds.contains($0.id) }
            restored.append(contentsOf: extras)
            queue = restored
            currentIndex = queue.firstIndex(where: { $0.id == current.id }) ?? 0
        } else {
            var remaining = queue.enumerated().compactMap { idx, item -> EffectiveTrack? in
                idx == currentIndex ? nil : item
            }
            remaining.sort { a, b in
                let dA = a.discNumber ?? 1
                let dB = b.discNumber ?? 1
                if dA != dB { return dA < dB }
                return (a.trackNumber ?? Int.max) < (b.trackNumber ?? Int.max)
            }
            queue = [current] + remaining
            currentIndex = 0
        }
        isNextTrackPreScheduled = false
        nextGaplessDecoder = nil
        saveQueueState()
    }

    func cycleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
        onQueueToast?(repeatMode.label == "Off" ? "Repeat Off" : repeatMode.label, repeatMode.systemImage)
    }

    // MARK: - Core Bit-Perfect Session & Engine Configuration

    private func startTrack(at index: Int, startPaused: Bool) {
        guard index >= 0 && index < queue.count else { return }
        let track = queue[index]

        guard track.isSupported else {
            playbackErrorBanner = "\(track.title): \(track.unsupportedReason ?? "Unsupported format")"
            return
        }

        guard let fileURL = onResolveTrackURL?(track.raw) ?? fallbackURL(for: track.raw) else {
            playbackErrorBanner = "Audio file unavailable (check external drive or folder permission)"
            return
        }

        if let prev = currentTrack, currentTime > 10 {
            history.insert(prev, at: 0)
            if history.count > 100 { history.removeLast() }
            if let tid = prev.raw.id {
                onTrackFinishedListening?(tid, currentTime, signalPath.verification.isBitPerfect)
            }
        }

        do {
            let decoder = try AVAudioFileDecoder(fileURL: fileURL)
            generationToken &+= 1
            let token = generationToken

            playerNode.stop()
            engine.stop()

            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
            try session.setPreferredSampleRate(decoder.sampleRate)
            try session.setPreferredIOBufferDuration(preferredBufferMilliseconds / 1000.0)
            if !startPaused {
                try session.setActive(true)
            }

            let format = decoder.processingFormat
            engine.disconnectNodeOutput(playerNode)
            engine.disconnectNodeOutput(eqNode)

            // Keep eqNode connected in graph; when bitPerfectMode is ON or eqEnabled is OFF,
            // eqNode.bypass = true passes PCM buffers through untouched while allowing instant
            // zero-glitch live toggling of EQ and Bit-Perfect mode during playback.
            engine.connect(playerNode, to: eqNode, format: format)
            engine.connect(eqNode, to: engine.mainMixerNode, format: format)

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

            applyDSPAndRefreshSignalPath()

            if !bitPerfectMode && crossfadeEnabled && !startPaused {
                self.trackStartFadeRemaining = min(2.2, max(0.6, crossfadeSeconds * 0.5))
                engine.mainMixerNode.outputVolume = nominalMixerVolume * 0.15
            } else {
                self.trackStartFadeRemaining = 0.0
            }

            onTrackChanged?(track)

            if !startPaused {
                try engine.start()
                scheduleChunksIfNeeded(token: token)
                playerNode.play()
                isPlaying = true
            } else {
                // Keep AVAudioSession inactive on silent launch restoration so we never
                // interrupt other audio apps until the user explicitly taps Play.
                isPlaying = false
            }

            saveQueueState()

            Task {
                self.currentArtworkImage = await ArtworkCache.shared.image(forKey: track.artworkKey, fullResolution: true)
                self.updateNowPlayingInfo()
            }
            updateNowPlayingInfo()
        } catch {
            AppLogger.audio.error("Failed to open/play \(fileURL.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            playbackErrorBanner = "Cannot play \"\(track.title)\": \(error.localizedDescription)"
            isPlaying = false
        }
    }

    private func scheduleChunksIfNeeded(token: UInt64) {
        guard token == generationToken, let decoder = activeDecoder else { return }
        let chunkFrames = AVAudioFrameCount(max(4096, Int(decoder.sampleRate * chunkDurationSeconds)))

        while scheduledChunkCount < maxScheduledChunks {
            do {
                if let buffer = try decoder.readChunk(frameCount: chunkFrames) {
                    scheduledChunkCount += 1
                    playerNode.scheduleBuffer(buffer) { [weak self] in
                        Task { @MainActor [weak self] in
                            guard let self, self.generationToken == token else { return }
                            self.scheduledChunkCount = max(0, self.scheduledChunkCount - 1)
                            self.scheduleChunksIfNeeded(token: token)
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

    private func prepareGaplessNextIfPossible(token: UInt64) {
        guard let nextIdx = nextTrackIndex(),
              let currentDecoder = activeDecoder else { return }
        let nextTrack = queue[nextIdx]
        guard nextTrack.isSupported,
              let nextURL = onResolveTrackURL?(nextTrack.raw) ?? fallbackURL(for: nextTrack.raw),
              let nextDecoder = try? AVAudioFileDecoder(fileURL: nextURL) else {
            return
        }

        guard abs(nextDecoder.sampleRate - currentDecoder.sampleRate) < 1.0 &&
              nextDecoder.channelCount == currentDecoder.channelCount else {
            return
        }

        isNextTrackPreScheduled = true
        nextGaplessDecoder = nextDecoder
        let chunkFrames = AVAudioFrameCount(max(4096, Int(nextDecoder.sampleRate * chunkDurationSeconds)))
        if let firstNextBuffer = try? nextDecoder.readChunk(frameCount: chunkFrames) {
            scheduledChunkCount += 1
            playerNode.scheduleBuffer(firstNextBuffer) { [weak self] in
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

        if repeatMode == .one {
            seek(to: 0)
            if !isPlaying { resume() }
            return
        }

        guard let nextIdx = nextTrackIndex() else {
            isPlaying = false
            currentTime = duration
            currentAudioLevel = 0
            currentPeakLevel = 0
            updateNowPlayingInfo()
            return
        }

        if isNextTrackPreScheduled,
           let promotedDecoder = nextGaplessDecoder {
            let previousTotalFrames = activeDecoder?.totalFrames ?? 0
            let nextTrack = queue[nextIdx]
            activeDecoder = promotedDecoder
            nextGaplessDecoder = nil
            isNextTrackPreScheduled = false
            crossfadeTriggerLock = false
            currentTrack = nextTrack
            currentIndex = nextIdx
            // playerNode.sampleTime continues monotonically across gapless buffers; subtracting the
            // finished track's totalFrames aligns (baseSeekFrame + playerTime.sampleTime) == 0 at frame 0 of the next track.
            baseSeekFrame -= previousTotalFrames
            currentTime = 0
            duration = promotedDecoder.durationSeconds
            applyDSPAndRefreshSignalPath()
            scheduleChunksIfNeeded(token: generationToken)
            saveQueueState()
            onTrackChanged?(nextTrack)
            Task {
                self.currentArtworkImage = await ArtworkCache.shared.image(forKey: nextTrack.artworkKey, fullResolution: true)
                self.updateNowPlayingInfo()
            }
        } else {
            startTrack(at: nextIdx, startPaused: false)
        }
    }

    private func nextTrackIndex() -> Int? {
        guard !queue.isEmpty else { return nil }
        if currentIndex + 1 < queue.count {
            return currentIndex + 1
        }
        if repeatMode == .all {
            return 0
        }
        return nil
    }

    private func applyDSPAndRefreshSignalPath() {
        if bitPerfectMode {
            nominalMixerVolume = 1.0
            engine.mainMixerNode.outputVolume = 1.0
            for band in eqNode.bands {
                band.gain = 0.0
                band.bypass = true
            }
            eqNode.globalGain = 0.0
            eqNode.bypass = true
        } else {
            if replayGainEnabled, let rgDb = currentTrack?.replayGainTrackDb ?? currentTrack?.replayGainAlbumDb {
                let linear = pow(10.0, Float(rgDb) / 20.0)
                nominalMixerVolume = min(1.0, max(0.1, linear))
            } else {
                nominalMixerVolume = 1.0
            }
            engine.mainMixerNode.outputVolume = nominalMixerVolume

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
            currentRoute: session.currentRoute,
            mixerVolume: nominalMixerVolume,
            bitPerfectModeEnabled: bitPerfectMode,
            replayGainEnabled: replayGainEnabled,
            eqEnabled: eqEnabled,
            crossfadeEnabled: crossfadeEnabled
        )
    }

    // MARK: - 30Hz Sample-Accurate Position Polling, Smooth Crossfade & Sleep Timer Tick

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

        guard isPlaying,
              let decoder = activeDecoder,
              let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            if !isPlaying && (currentAudioLevel > 0.001 || currentPeakLevel > 0.001) {
                currentAudioLevel *= 0.75
                currentPeakLevel *= 0.75
            }
            return
        }

        // 2. Smooth audio level metering
        let targetRMS = decoder.lastChunkRMSLevel
        let targetPeak = decoder.lastChunkPeakLevel
        currentAudioLevel = currentAudioLevel * 0.80 + targetRMS * 0.20
        currentPeakLevel = currentPeakLevel * 0.78 + targetPeak * 0.22

        // 3. Track-start crossfade fade-in envelope
        if trackStartFadeRemaining > 0 && !bitPerfectMode {
            trackStartFadeRemaining = max(0, trackStartFadeRemaining - dt)
            let totalFadeIn = max(0.5, min(2.2, crossfadeSeconds * 0.5))
            let progress = Float(1.0 - (trackStartFadeRemaining / totalFadeIn))
            engine.mainMixerNode.outputVolume = nominalMixerVolume * min(1.0, max(0.15, progress))
        }

        // 4. Sample-accurate timestamp update
        let currentSample = baseSeekFrame + playerTime.sampleTime
        let seconds = Double(max(0, currentSample)) / decoder.sampleRate
        if seconds.isFinite {
            currentTime = min(duration, max(0, seconds))
            let secInt = Int(currentTime)
            if secInt != lastSavedSecond && secInt % 5 == 0 {
                lastSavedSecond = secInt
                saveQueueState()
            }

            // 5. Outgoing track crossfade envelope & transition
            if !bitPerfectMode && crossfadeEnabled && duration > crossfadeSeconds * 2.2 {
                let remaining = duration - currentTime
                if remaining <= crossfadeSeconds && remaining > 0.12 {
                    let fadeOutRatio = Float(max(0.08, remaining / crossfadeSeconds))
                    engine.mainMixerNode.outputVolume = nominalMixerVolume * fadeOutRatio
                } else if remaining <= 0.12 && !crossfadeTriggerLock && nextTrackIndex() != nil {
                    crossfadeTriggerLock = true
                    engine.mainMixerNode.outputVolume = nominalMixerVolume
                    handleTrackCompletion()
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
    }

    private func updateNowPlayingInfo() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: max(0, currentIndex),
            MPNowPlayingInfoPropertyPlaybackQueueCount: queue.count
        ]

        if let image = currentArtworkImage {
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            info[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MARK: - Audio Session Notifications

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
            }
        }
        refreshSignalPath()
    }

    private func fallbackURL(for track: TrackRecord) -> URL? {
        let url = URL(fileURLWithPath: track.absolutePathBookmarkHint)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
