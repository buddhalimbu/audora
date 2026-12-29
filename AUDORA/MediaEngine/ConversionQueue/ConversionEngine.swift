import AVFoundation

/// Converts one file. Returns a checked file in a private work folder.
enum ConversionEngine {
    static func convert(_ item: MediaItem, settings: ConversionSettings, range: ClosedRange<Double>?,
                        progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let resolved = settings.resolved(sourceRate: item.sampleRate, sourceChannels: item.channels)
        let wanted = range.map { $0.upperBound - $0.lowerBound } ?? item.duration
        let estimate = resolved.estimatedBytes(seconds: wanted, format: settings.format)
        if [.wav, .aiff].contains(settings.format), estimate > 4_000_000_000 {
            throw AudoraError.fileTooLarge(settings.format.name)
        }
        try Storage.requireSpace(for: estimate)
        guard FileManager.default.fileExists(atPath: item.url.path) else { throw AudoraError.fileMissing }

        let asset = MediaInspector.asset(item.url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw AudoraError.noAudioTrack }
        let trackRange = try await track.load(.timeRange)
        let folder = try Storage.newWorkFolder()
        let output = folder.appendingPathComponent("output.\(settings.format.ext)")
        do {
            let reader = try PCMReader(asset: asset, track: track, sampleRate: resolved.sampleRate,
                                       channels: resolved.channels, range: range)
            let encoder = try EncoderFactory.make(url: output, settings: settings, resolved: resolved)
            let total = max(1, wanted * resolved.sampleRate)
            var reported = 0.0
            var more = true
            while more {
                if Task.isCancelled {
                    reader.cancel()
                    throw AudoraError.cancelled
                }
                more = try autoreleasepool {
                    try reader.next { samples, frames in try encoder.write(samples, frames: frames) }
                }
                let now = min(0.99, Double(reader.framesRead) / total)
                if now - reported >= 0.01 {
                    reported = now
                    progress(now)
                }
            }
            try encoder.finish()
            let seconds = Double(reader.framesRead) / resolved.sampleRate
            guard seconds > 0 else { throw AudoraError.noAudioTrack }
            // A damaged file can end early without an error. Don’t call that a success.
            let start = max(range?.lowerBound ?? 0, trackRange.start.seconds)
            let end = min(range?.upperBound ?? .infinity, trackRange.end.seconds)
            if end - start > 2, seconds < (end - start) * 0.9 { throw AudoraError.invalidMedia }
            try OutputVerifier.verify(output, format: settings.format, resolved: resolved, expected: seconds)
            progress(1)
            return output
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw AudoraError.wrap(error)
        }
    }
}
