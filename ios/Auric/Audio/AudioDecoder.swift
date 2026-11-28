import AVFoundation
import Foundation

/// Protocol for audio file decoding so future external decoders (e.g. DSD/WavPack) can plug into the bit-perfect engine.
protocol AudioDecoder: AnyObject {
    var fileURL: URL { get }
    var processingFormat: AVAudioFormat { get }
    var sampleRate: Double { get }
    var channelCount: AVAudioChannelCount { get }
    var totalFrames: AVAudioFramePosition { get }
    var currentFrame: AVAudioFramePosition { get }
    var durationSeconds: TimeInterval { get }

    func seek(toFrame frame: AVAudioFramePosition) throws
    func readChunk(frameCount: AVAudioFrameCount) throws -> AVAudioPCMBuffer?
}

final class AVAudioFileDecoder: AudioDecoder {
    let fileURL: URL
    private let audioFile: AVAudioFile
    let processingFormat: AVAudioFormat
    let sampleRate: Double
    let channelCount: AVAudioChannelCount
    let totalFrames: AVAudioFramePosition

    var currentFrame: AVAudioFramePosition {
        audioFile.framePosition
    }

    var durationSeconds: TimeInterval {
        guard sampleRate > 0 else { return 0 }
        return Double(totalFrames) / sampleRate
    }

    init(fileURL: URL) throws {
        self.fileURL = fileURL
        self.audioFile = try AVAudioFile(forReading: fileURL, commonFormat: .pcmFormatFloat32, interleaved: false)
        self.processingFormat = audioFile.processingFormat
        self.sampleRate = audioFile.processingFormat.sampleRate
        self.channelCount = audioFile.processingFormat.channelCount
        self.totalFrames = audioFile.length
    }

    func seek(toFrame frame: AVAudioFramePosition) throws {
        let clamped = max(0, min(frame, totalFrames))
        audioFile.framePosition = clamped
    }

    func readChunk(frameCount: AVAudioFrameCount) throws -> AVAudioPCMBuffer? {
        let remaining = totalFrames - audioFile.framePosition
        guard remaining > 0 else { return nil }
        let framesToRead = AVAudioFrameCount(min(Int64(frameCount), remaining))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: processingFormat, frameCapacity: framesToRead) else {
            return nil
        }
        try audioFile.read(into: buffer, frameCount: framesToRead)
        if buffer.frameLength == 0 {
            return nil
        }
        return buffer
    }
}
