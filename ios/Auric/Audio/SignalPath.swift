import AVFoundation
import Foundation

struct SignalSourceInfo: Sendable, Equatable {
    var codec: String
    var bitDepth: Int?
    var sampleRate: Int
    var channels: Int
    var isLossless: Bool
    var bitrateKbps: Int?
}

struct SignalEngineInfo: Sendable, Equatable {
    var pcmFormatDescription: String
    var processingSampleRate: Int
    var mixerVolume: Float
    var bitPerfectModeEnabled: Bool
    var replayGainActive: Bool
    var eqActive: Bool
    var crossfadeActive: Bool
}

struct SignalOutputInfo: Sendable, Equatable {
    var routeName: String
    var portTypeRaw: String
    var portDisplayName: String
    var sessionSampleRate: Int
    var outputLatencyMs: Double
    var isUSBAudio: Bool
    var isBluetooth: Bool
    var isAirPlay: Bool
}

enum BitPerfectVerification: Sendable, Equatable {
    case bitPerfect
    case compromised(reasons: [String])

    var isBitPerfect: Bool {
        if case .bitPerfect = self { return true }
        return false
    }

    var headline: String {
        switch self {
        case .bitPerfect:
            return "Bit-Perfect Lossless Signal Path"
        case .compromised(let reasons):
            return reasons.first ?? "Modified Signal Path"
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
        currentRoute: AVAudioSessionRouteDescription,
        mixerVolume: Float,
        bitPerfectModeEnabled: Bool,
        replayGainEnabled: Bool,
        eqEnabled: Bool,
        crossfadeEnabled: Bool
    ) -> SignalPathSnapshot {
        let source = SignalSourceInfo(
            codec: track?.codec ?? "PCM",
            bitDepth: track?.bitDepth,
            sampleRate: track?.sampleRate ?? Int(sessionSampleRate.rounded()),
            channels: track?.channels ?? 2,
            isLossless: track?.isLossless ?? true,
            bitrateKbps: track?.bitrateKbps
        )

        let engine = SignalEngineInfo(
            pcmFormatDescription: "32-bit Float PCM (Unity)",
            processingSampleRate: source.sampleRate,
            mixerVolume: mixerVolume,
            bitPerfectModeEnabled: bitPerfectModeEnabled,
            replayGainActive: replayGainEnabled && !bitPerfectModeEnabled,
            eqActive: eqEnabled && !bitPerfectModeEnabled,
            crossfadeActive: crossfadeEnabled && !bitPerfectModeEnabled
        )

        let port = currentRoute.outputs.first
        let portType = port?.portType ?? .builtInSpeaker
        let routeName = port?.portName ?? "iPhone Speaker"
        let isUSB = (portType == .usbAudio)
        let isBT = (portType == .bluetoothA2DP || portType == .bluetoothLE || portType == .bluetoothHFP)
        let isAirPlay = (portType == .airPlay)
        let actualSessionRate = Int(sessionSampleRate.rounded())

        let output = SignalOutputInfo(
            routeName: routeName,
            portTypeRaw: portType.rawValue,
            portDisplayName: Self.friendlyPortName(for: portType),
            sessionSampleRate: actualSessionRate,
            outputLatencyMs: (outputLatency * 1000.0),
            isUSBAudio: isUSB,
            isBluetooth: isBT,
            isAirPlay: isAirPlay
        )

        var reasons: [String] = []
        if !source.isLossless {
            reasons.append("Source file is lossy (\(source.codec))")
        }
        if !bitPerfectModeEnabled {
            reasons.append("Bit-Perfect Mode is turned off in Settings")
        }
        if engine.replayGainActive {
            reasons.append("ReplayGain enabled")
        }
        if engine.eqActive {
            reasons.append("Equalizer DSP enabled")
        }
        if engine.crossfadeActive {
            reasons.append("Crossfade DSP enabled")
        }
        if abs(mixerVolume - 1.0) > 0.001 {
            reasons.append(String(format: "Software gain active (%.0f%%)", mixerVolume * 100))
        }
        if isBT {
            reasons.append("Bluetooth re-encodes audio")
        } else if isAirPlay {
            reasons.append("AirPlay resamples or re-encodes audio")
        } else if !isUSB {
            reasons.append("Internal \(output.portDisplayName) (\(actualSessionRate / 1000) kHz mixer)")
        }
        if abs(actualSessionRate - source.sampleRate) > 1 {
            let khz = Formatters.formatSampleRate(actualSessionRate)
            reasons.append("Output running at \(khz)")
        }

        let verification: BitPerfectVerification
        if isUSB &&
            abs(actualSessionRate - source.sampleRate) <= 1 &&
            abs(mixerVolume - 1.0) <= 0.001 &&
            bitPerfectModeEnabled &&
            !engine.replayGainActive &&
            !engine.eqActive &&
            !engine.crossfadeActive &&
            source.isLossless {
            verification = .bitPerfect
        } else {
            verification = .compromised(reasons: reasons.isEmpty ? ["Non-USB output route"] : reasons)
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
