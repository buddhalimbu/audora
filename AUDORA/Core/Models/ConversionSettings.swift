import Foundation

enum ChannelChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case source, mono, stereo
    var id: String { rawValue }
    var name: String { self == .source ? "Same as original" : rawValue.capitalized }
}

enum EncodeQuality: String, CaseIterable, Identifiable, Codable, Sendable {
    case fast, balanced, best
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    /// LAME’s own scale: 0 is slowest and best, 9 is fastest.
    var lame: Int32 { switch self { case .fast: return 7; case .balanced: return 5; case .best: return 2 } }
}

struct ConversionSettings: Codable, Hashable, Sendable {
    var format: AudioFormat = .mp3
    var bitrate = 320
    /// nil keeps the original sample rate where the format allows it.
    var sampleRate: Double?
    var channels: ChannelChoice = .source
    var bitDepth = 16
    var quality: EncodeQuality = .best

    static let sampleRates: [Double] = [32_000, 44_100, 48_000]

    struct Resolved: Equatable, Sendable {
        var sampleRate: Double
        var channels: Int
        var bitrate: Int
        var bitDepth: Int

        func estimatedBytes(seconds: Double, format: AudioFormat) -> Int64 {
            let perSecond = format.isCompressed
                ? Double(bitrate) * 125
                : sampleRate * Double(channels * bitDepth / 8)
            return Int64(max(0, seconds) * perSecond) + 4096
        }
    }

    /// The exact values the encoder will get for a given source.
    func resolved(sourceRate: Double, sourceChannels: Int) -> Resolved {
        let count: Int
        switch channels {
        case .source: count = min(max(sourceChannels, 1), 2)
        case .mono: count = 1
        case .stereo: count = 2
        }
        var rate = sampleRate ?? sourceRate
        if format.isCompressed, !Self.sampleRates.contains(rate) {
            rate = Int(rate) % 11_025 == 0 ? 44_100 : 48_000
        }
        rate = min(max(rate, 8_000), 192_000)
        let allowed = format.bitrates(sampleRate: rate, channels: count)
        let bits = allowed.last { $0 <= bitrate } ?? allowed.first ?? 0
        return Resolved(sampleRate: rate, channels: count, bitrate: bits, bitDepth: bitDepth)
    }
}
