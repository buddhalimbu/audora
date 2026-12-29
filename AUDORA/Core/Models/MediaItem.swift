import Foundation

/// A video or audio file that is ready to convert.
struct MediaItem: Identifiable, Hashable, Sendable {
    let id = UUID()
    let url: URL
    let originalName: String
    let fileSize: Int64
    let duration: Double
    let audioCodec: String
    let sampleRate: Double
    let channels: Int
    let videoSize: CGSize?
    let videoCodec: String?
    /// Keeps the private copy alive. nil when the file is in the library.
    let lease: TemporaryFile?

    var hasVideo: Bool { videoSize != nil }
    var baseName: String { (originalName as NSString).deletingPathExtension }
    var inputFormat: String { (originalName as NSString).pathExtension.uppercased() }

    var videoSummary: String? {
        guard let videoSize else { return nil }
        let short = Int(min(videoSize.width, videoSize.height))
        return [short >= 2160 ? "4K" : "\(short)p", videoCodec].compactMap { $0 }.joined(separator: " ")
    }

    var audioSummary: String {
        "\(audioCodec), \(Format.channels(channels).lowercased()), \(Format.rate(sampleRate))"
    }

    static func == (a: MediaItem, b: MediaItem) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
