import AVFoundation

/// Reads only the sound of a file, in small chunks, as float samples.
/// Video frames are never decoded and the file is never loaded whole.
final class PCMReader {
    let sampleRate: Double
    let channels: Int
    private(set) var framesRead: Int64 = 0
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private var scratch: [Float] = []

    init(asset: AVAsset, track: AVAssetTrack, sampleRate: Double, channels: Int, range: ClosedRange<Double>?) throws {
        self.sampleRate = sampleRate
        self.channels = channels
        do { reader = try AVAssetReader(asset: asset) } catch { throw AudoraError.wrap(error) }
        output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw AudoraError.unsupportedMedia }
        reader.add(output)
        if let range {
            reader.timeRange = CMTimeRange(
                start: CMTime(seconds: range.lowerBound, preferredTimescale: 48_000),
                end: CMTime(seconds: range.upperBound, preferredTimescale: 48_000))
        }
        guard reader.startReading() else { throw Self.readFailure(reader.error) }
    }

    /// Hands the next chunk to `body`. Returns false at the end of the sound.
    func next(_ body: (UnsafePointer<Float>, Int) throws -> Void) throws -> Bool {
        guard let sample = output.copyNextSampleBuffer() else {
            if reader.status == .failed { throw Self.readFailure(reader.error) }
            if reader.status == .cancelled { throw AudoraError.cancelled }
            return false
        }
        guard let block = CMSampleBufferGetDataBuffer(sample) else { return true }
        let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
        guard count >= channels else { return true }
        if scratch.count < count { scratch = [Float](repeating: 0, count: count) }
        let status = CMBlockBufferCopyDataBytes(
            block, atOffset: 0, dataLength: count * MemoryLayout<Float>.size, destination: &scratch)
        guard status == kCMBlockBufferNoErr else { throw AudoraError.invalidMedia }
        let frames = count / channels
        framesRead += Int64(frames)
        try scratch.withUnsafeBufferPointer { try body($0.baseAddress!, frames) }
        return true
    }

    func cancel() { reader.cancelReading() }

    private static func readFailure(_ error: Error?) -> AudoraError {
        guard let error else { return .invalidMedia }
        let mapped = AudoraError.wrap(error)
        if case .exportFailed = mapped { return .invalidMedia }
        return mapped
    }
}
