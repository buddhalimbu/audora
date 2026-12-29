import Accelerate
import AVFoundation

enum WaveformGenerator {
    /// Loudest point in each of `bars` equal slices, scaled 0...1.
    static func peaks(for item: MediaItem, bars: Int) async throws -> [Float] {
        let work = Task.detached(priority: .userInitiated) { () -> [Float] in
            let asset = MediaInspector.asset(item.url)
            guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw AudoraError.noAudioTrack }
            let reader = try PCMReader(asset: asset, track: track, sampleRate: 8_000, channels: 1, range: nil)
            var peaks = [Float](repeating: 0, count: bars)
            let perBar = max(1, Int(item.duration * 8_000) / bars + 1)
            var position = 0
            var more = true
            while more {
                try Task.checkCancellation()
                more = try autoreleasepool {
                    try reader.next { samples, frames in
                        var offset = 0
                        while offset < frames {
                            let bar = min(bars - 1, position / perBar)
                            let room = bar == bars - 1 ? frames - offset : perBar - position % perBar
                            let count = min(frames - offset, room)
                            var peak: Float = 0
                            vDSP_maxmgv(samples + offset, 1, &peak, vDSP_Length(count))
                            peaks[bar] = max(peaks[bar], peak)
                            offset += count
                            position += count
                        }
                    }
                }
            }
            let top = peaks.max() ?? 0
            return top > 0.0001 ? peaks.map { $0 / top } : peaks
        }
        return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
    }
}
