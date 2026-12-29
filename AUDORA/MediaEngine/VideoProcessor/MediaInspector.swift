import AVFoundation
import UIKit

/// Reads the details of a video or audio file without converting it.
enum MediaInspector {
    static func asset(_ url: URL) -> AVURLAsset {
        AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    }

    static func inspect(_ url: URL, originalName: String, lease: TemporaryFile?) async throws -> MediaItem {
        let asset = asset(url)
        let tracks: [AVAssetTrack]
        let duration: CMTime
        do {
            let (readable, protected) = try await asset.load(.isReadable, .hasProtectedContent)
            if protected { throw AudoraError.protectedMedia }
            guard readable else { throw AudoraError.unsupportedMedia }
            (tracks, duration) = try await asset.load(.tracks, .duration)
        } catch let error as AudoraError {
            throw error
        } catch {
            let known = (UTTypeCheck.supported(url))
            throw known ? AudoraError.invalidMedia : AudoraError.unsupportedMedia
        }
        guard let audio = tracks.first(where: { $0.mediaType == .audio }) else { throw AudoraError.noAudioTrack }
        let formats = try await audio.load(.formatDescriptions)
        guard let description = formats.first,
              let basic = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
              basic.mSampleRate > 0, basic.mChannelsPerFrame > 0,
              duration.seconds.isFinite, duration.seconds > 0
        else { throw AudoraError.invalidMedia }

        var size: CGSize?
        var codec: String?
        if let video = tracks.first(where: { $0.mediaType == .video }) {
            let (natural, transform, descriptions) = try await video.load(
                .naturalSize, .preferredTransform, .formatDescriptions)
            let box = CGRect(origin: .zero, size: natural).applying(transform)
            size = CGSize(width: abs(box.width), height: abs(box.height))
            codec = descriptions.first.map { videoName(CMFormatDescriptionGetMediaSubType($0)) }
        }
        return MediaItem(
            url: url, originalName: originalName, fileSize: Storage.size(of: url), duration: duration.seconds,
            audioCodec: audioName(basic.mFormatID), sampleRate: basic.mSampleRate,
            channels: Int(basic.mChannelsPerFrame), videoSize: size, videoCodec: codec, lease: lease)
    }

    private static func audioName(_ id: AudioFormatID) -> String {
        switch id {
        case kAudioFormatMPEG4AAC: return "AAC"
        case kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2: return "HE-AAC"
        case kAudioFormatMPEGLayer3: return "MP3"
        case kAudioFormatLinearPCM: return "PCM"
        case kAudioFormatAppleLossless: return "Apple Lossless"
        case kAudioFormatFLAC: return "FLAC"
        case kAudioFormatOpus: return "Opus"
        case kAudioFormatAC3: return "Dolby Digital"
        case kAudioFormatEnhancedAC3: return "Dolby Digital Plus"
        default: return fourCC(id)
        }
    }

    private static func videoName(_ id: FourCharCode) -> String {
        switch id {
        case kCMVideoCodecType_H264: return "H.264"
        case kCMVideoCodecType_HEVC, kCMVideoCodecType_HEVCWithAlpha: return "HEVC"
        case kCMVideoCodecType_AV1: return "AV1"
        case kCMVideoCodecType_AppleProRes422, kCMVideoCodecType_AppleProRes422HQ: return "ProRes"
        default: return fourCC(id)
        }
    }

    private static func fourCC(_ code: UInt32) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> UInt32($0)) }
        return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
    }
}

private enum UTTypeCheck {
    static func supported(_ url: URL) -> Bool {
        ["mp4", "mov", "m4v", "mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "3gp", "flac"]
            .contains(url.pathExtension.lowercased())
    }
}

/// Video thumbnails, made once and kept in memory while there is room.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    func thumbnail(for item: MediaItem) async -> UIImage? {
        guard item.hasVideo else { return nil }
        let key = item.id.uuidString as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let generator = AVAssetImageGenerator(asset: MediaInspector.asset(item.url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1080, height: 1080)
        let time = CMTime(seconds: min(1, item.duration / 2), preferredTimescale: 600)
        guard let image = try? await generator.image(at: time).image else { return nil }
        let result = UIImage(cgImage: image)
        cache.setObject(result, forKey: key)
        return result
    }
}
