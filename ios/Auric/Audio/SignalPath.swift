import AVFoundation
import Foundation

struct SignalSourceInfo: Sendable, Equatable {
    var codec: String
    var bitDepth: Int?
    var sampleRate: Int
    var channels: Int
    var isLossless: Bool
    var bitrateKbps: Int?
    var replayGainTrackDb: Double?
    var replayGainAlbumDb: Double?

    var resolutionSummary: String {
        var parts: [String] = []
        if let depth = bitDepth {
            parts.append("\(depth)-bit")
        }
        parts.append(Formatters.formatSampleRate(sampleRate))
        return parts.joined(separator: " / ")
    }
}

struct SignalEngineInfo: Sendable, Equatable {
    var pcmFormatDescription: String
    var processingSampleRate: Int
    var mixerVolume: Float
    var preampGainDb: Float
    var appliedReplayGainDb: Float
    var stereoBalance: Float
    var bitPerfectModeEnabled: Bool
    var replayGainActive: Bool
    var eqActive: Bool
    var eqPresetName: String
    var crossfadeActive: Bool
    var gaplessActive: Bool

    var bitPerfectBypassActive: Bool {
        bitPerfectModeEnabled
    }

    var mixerUnityGain: Bool {
        abs(mixerVolume - 1.0) <= 0.001
    }
}

struct SignalOutputInfo: Sendable, Equatable {
    var routeName: String
    var portTypeRaw: String
    var portDisplayName: String
    var sessionSampleRate: Int
    var outputLatencyMs: Double
    var ioBufferDurationMs: Double
    var isUSBAudio: Bool
    var isBluetooth: Bool
    var isAirPlay: Bool
    var isWiredHeadphones: Bool

    var portTypeDescription: String {
        portDisplayName
    }

    var hardwareSampleRate: Int {
        sessionSampleRate
    }
}

enum BitPerfectVerification: Sendable, Equatable {
    case bitPerfect
    case losslessDirect
    case compromised(reasons: [String])

    var isBitPerfect: Bool {
        if case .bitPerfect = self { return true }
        return false
    }

    var isLosslessClean: Bool {
        switch self {
        case .bitPerfect, .losslessDirect:
            return true
        case .compromised:
            return false
        }
    }

    var badgeTitle: String {
        switch self {
        case .bitPerfect:
            return "Bit-Perfect USB DAC"
        case .losslessDirect:
            return "Lossless Direct PCM"
        case .compromised:
            return "DSP Active"
        }
    }

    var badgeText: String {
        badgeTitle
    }

    var headline: String {
        switch self {
        case .bitPerfect:
            return "Bit-exact PCM delivered to external digital output with zero resampling or DSP."
        case .losslessDirect:
            return "Unity-gain lossless PCM path with all software DSP bypassed."
        case .compromised(let reasons):
            return reasons.joined(separator: " · ")
        }
    }
}

struct SignalPathSnapshot: Sendable, Equatable {
    var source: SignalSourceInfo
    var engine: SignalEngineInfo
    var output: SignalOutputInfo
    var verification: BitPerfectVerification

    static func evaluate(
        track: EffectiveTrack?,
        sessionSampleRate: Double,
        outputLatency: TimeInterval,
        ioBufferDuration: TimeInterval = 0.030,
        currentRoute: AVAudioSessionRouteDescription,
        mixerVolume: Float,
        preampGainDb: Float = 0.0,
        appliedReplayGainDb: Float = 0.0,
        stereoBalance: Float = 0.0,
        bitPerfectModeEnabled: Bool,
        replayGainEnabled: Bool,
        eqEnabled: Bool,
        eqPresetName: String = "Flat",
        crossfadeEnabled: Bool,
        gaplessEnabled: Bool = true
    ) -> SignalPathSnapshot {
        let source = SignalSourceInfo(
            codec: track?.codec ?? "PCM",
            bitDepth: track?.bitDepth,
            sampleRate: track?.sampleRate ?? Int(sessionSampleRate.rounded()),
            channels: track?.channels ?? 2,
            isLossless: track?.isLossless ?? true,
            bitrateKbps: track?.bitrateKbps,
            replayGainTrackDb: track?.replayGainTrackDb,
            replayGainAlbumDb: track?.replayGainAlbumDb
        )

        let engine = SignalEngineInfo(
            pcmFormatDescription: bitPerfectModeEnabled ? "32-bit Float PCM (Unity 0.0 dBFS)" : "64-Bit Biquad DSP / 32-Bit PCM",
            processingSampleRate: source.sampleRate,
            mixerVolume: mixerVolume,
            preampGainDb: bitPerfectModeEnabled ? 0.0 : preampGainDb,
            appliedReplayGainDb: (replayGainEnabled && !bitPerfectModeEnabled) ? appliedReplayGainDb : 0.0,
            stereoBalance: bitPerfectModeEnabled ? 0.0 : stereoBalance,
            bitPerfectModeEnabled: bitPerfectModeEnabled,
            replayGainActive: replayGainEnabled && !bitPerfectModeEnabled,
            eqActive: eqEnabled && !bitPerfectModeEnabled,
            eqPresetName: (eqEnabled && !bitPerfectModeEnabled) ? eqPresetName : "Bypassed",
            crossfadeActive: crossfadeEnabled && !bitPerfectModeEnabled,
            gaplessActive: gaplessEnabled
        )

        let port = currentRoute.outputs.first
        let portType = port?.portType ?? .builtInSpeaker
        let routeName = port?.portName ?? "iPhone Speaker"
        let isUSB = (portType == .usbAudio)
        let isWired = (portType == .headphones || portType == .lineOut)
        let isBT = (portType == .bluetoothA2DP || portType == .bluetoothLE || portType == .bluetoothHFP)
        let isAirPlay = (portType == .airPlay)
        let actualSessionRate = Int(sessionSampleRate.rounded())

        let output = SignalOutputInfo(
            routeName: routeName,
            portTypeRaw: portType.rawValue,
            portDisplayName: Self.friendlyPortName(for: portType),
            sessionSampleRate: actualSessionRate,
            outputLatencyMs: (outputLatency * 1000.0),
            ioBufferDurationMs: (ioBufferDuration * 1000.0),
            isUSBAudio: isUSB,
            isBluetooth: isBT,
            isAirPlay: isAirPlay,
            isWiredHeadphones: isWired
        )

        var reasons: [String] = []
        if !source.isLossless {
            reasons.append("Source is lossy (\(source.codec))")
        }
        if !bitPerfectModeEnabled {
            reasons.append("Bit-Perfect Mode is off")
        }
        if engine.replayGainActive {
            reasons.append(String(format: "Sound Check (%+.1f dB)", engine.appliedReplayGainDb))
        }
        if engine.eqActive {
            reasons.append("6-Band EQ (\(eqPresetName))")
        }
        if engine.crossfadeActive {
            reasons.append("Dual-Deck Crossfade")
        }
        if abs(engine.stereoBalance) > 0.01 {
            reasons.append("Stereo Balance adjusted")
        }
        if abs(mixerVolume - 1.0) > 0.001 && !engine.replayGainActive {
            reasons.append(String(format: "Software gain (%.0f%%)", mixerVolume * 100))
        }
        if isBT {
            reasons.append("Bluetooth audio encoding")
        } else if isAirPlay {
            reasons.append("AirPlay wireless stream")
        }
        if abs(actualSessionRate - source.sampleRate) > 1 {
            let khz = Formatters.formatSampleRate(actualSessionRate)
            reasons.append("Hardware running at \(khz)")
        }

        let isUnityDSP = bitPerfectModeEnabled &&
            !engine.replayGainActive &&
            !engine.eqActive &&
            !engine.crossfadeActive &&
            abs(mixerVolume - 1.0) <= 0.001 &&
            abs(engine.stereoBalance) <= 0.001 &&
            source.isLossless

        let verification: BitPerfectVerification
        if isUnityDSP && (isUSB || isWired) && abs(actualSessionRate - source.sampleRate) <= 1 {
            verification = .bitPerfect
        } else if isUnityDSP && !isBT && !isAirPlay {
            verification = .losslessDirect
        } else {
            verification = .compromised(reasons: reasons.isEmpty ? ["System mixer active"] : reasons)
        }

        return SignalPathSnapshot(
            source: source,
            engine: engine,
            output: output,
            verification: verification
        )
    }

    private static func friendlyPortName(for portType: AVAudioSession.Port) -> String {
        switch portType {
        case .usbAudio: return "USB DAC / Digital Audio"
        case .headphones: return "Wired Headphones"
        case .bluetoothA2DP: return "Bluetooth A2DP"
        case .bluetoothLE: return "Bluetooth LE Audio"
        case .bluetoothHFP: return "Bluetooth Hands-Free"
        case .airPlay: return "AirPlay"
        case .builtInSpeaker: return "Built-in Speaker"
        case .builtInReceiver: return "Built-in Receiver"
        case .HDMI: return "HDMI Audio"
        case .lineOut: return "Line Out"
        default: return portType.rawValue
        }
    }
}
