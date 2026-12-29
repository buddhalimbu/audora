import Foundation

/// Writes interleaved float samples to one audio file.
protocol AudioFileEncoder: AnyObject {
    func write(_ samples: UnsafePointer<Float>, frames: Int) throws
    func finish() throws
}

enum EncoderFactory {
    static func make(url: URL, settings: ConversionSettings, resolved: ConversionSettings.Resolved) throws -> AudioFileEncoder {
        settings.format == .mp3
            ? try MP3Encoder(url: url, resolved: resolved, quality: settings.quality)
            : try AppleEncoder(url: url, format: settings.format, resolved: resolved, quality: settings.quality)
    }
}
