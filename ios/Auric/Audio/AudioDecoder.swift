import Accelerate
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
    var lastChunkRMSLevel: Float { get }
    var lastChunkPeakLevel: Float { get }

    func seek(toFrame frame: AVAudioFramePosition) throws
    func readChunk(frameCount: AVAudioFrameCount) throws -> AVAudioPCMBuffer?
}

final class AVAudioFileDecoder: AudioDecoder {
    let fileURL: URL
    private let audioFile: AVAudioFile
    private let lock = NSLock()
    let processingFormat: AVAudioFormat
    let sampleRate: Double
    let channelCount: AVAudioChannelCount
    let totalFrames: AVAudioFramePosition

    private(set) var lastChunkRMSLevel: Float = 0.0
    private(set) var lastChunkPeakLevel: Float = 0.0

    var currentFrame: AVAudioFramePosition {
        lock.lock()
        defer { lock.unlock() }
        return audioFile.framePosition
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
        lock.lock()
        defer { lock.unlock() }
        let clamped = max(0, min(frame, totalFrames))
        audioFile.framePosition = clamped
    }

    func readChunk(frameCount: AVAudioFrameCount) throws -> AVAudioPCMBuffer? {
        lock.lock()
        defer { lock.unlock() }

        let remaining = totalFrames - audioFile.framePosition
        guard remaining > 0 else {
            lastChunkRMSLevel = 0
            lastChunkPeakLevel = 0
            return nil
        }
        let framesToRead = AVAudioFrameCount(min(Int64(frameCount), remaining))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: processingFormat, frameCapacity: framesToRead) else {
            return nil
        }
        try audioFile.read(into: buffer, frameCount: framesToRead)
        if buffer.frameLength == 0 {
            lastChunkRMSLevel = 0
            lastChunkPeakLevel = 0
            return nil
        }

        // Fast SIMD vDSP RMS & Peak metering on channel 0
        if let ch0 = buffer.floatChannelData?[0] {
            let count = vDSP_Length(min(buffer.frameLength, 4096))
            var rms: Float = 0
            var peak: Float = 0
            vDSP_rmsqv(ch0, 1, &rms, count)
            vDSP_maxmgv(ch0, 1, &peak, count)
            lastChunkRMSLevel = min(1.0, max(0.0, rms))
            lastChunkPeakLevel = min(1.0, max(0.0, peak))
        }

        return buffer
    }
}
