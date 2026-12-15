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
    var lastChunkLeftRMS: Float { get }
    var lastChunkRightRMS: Float { get }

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
    private(set) var lastChunkLeftRMS: Float = 0.0
    private(set) var lastChunkRightRMS: Float = 0.0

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
        let format = audioFile.processingFormat
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(
                domain: "com.paidguy.auric.AudioDecoder",
                code: -1001,
                userInfo: [NSLocalizedDescriptionKey: "Invalid audio format (sample rate or channel count is zero)."]
            )
        }
        self.processingFormat = format
        self.sampleRate = format.sampleRate
        self.channelCount = format.channelCount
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
            lastChunkLeftRMS = 0
            lastChunkRightRMS = 0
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
            lastChunkLeftRMS = 0
            lastChunkRightRMS = 0
            return nil
        }

        // Fast SIMD vDSP stereo RMS & Peak metering across Left and Right channels
        if let channels = buffer.floatChannelData {
            let count = vDSP_Length(min(buffer.frameLength, 4096))
            var rmsL: Float = 0
            var peakL: Float = 0
            vDSP_rmsqv(channels[0], 1, &rmsL, count)
            vDSP_maxmgv(channels[0], 1, &peakL, count)

            var rmsR: Float = rmsL
            var peakR: Float = peakL
            if channelCount > 1 {
                vDSP_rmsqv(channels[1], 1, &rmsR, count)
                vDSP_maxmgv(channels[1], 1, &peakR, count)
            }

            let clampedL = min(1.0, max(0.0, rmsL))
            let clampedR = min(1.0, max(0.0, rmsR))
            lastChunkLeftRMS = clampedL
            lastChunkRightRMS = clampedR
            lastChunkRMSLevel = (clampedL + clampedR) * 0.5
            lastChunkPeakLevel = min(1.0, max(0.0, max(peakL, peakR)))
        }

        return buffer
    }
}
