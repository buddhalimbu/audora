import AudioToolbox
import UniformTypeIdentifiers

enum AudioFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case mp3, m4a, aac, wav, aiff, caf

    var id: String { rawValue }
    var name: String { rawValue.uppercased() }
    var ext: String { rawValue }
    var isCompressed: Bool { self == .mp3 || self == .m4a || self == .aac }

    var detail: String {
        switch self {
        case .mp3: return "Plays anywhere"
        case .m4a: return "Apple devices"
        case .aac: return "Raw AAC"
        case .wav, .aiff: return "Lossless"
        case .caf: return "Apple audio"
        }
    }

    var type: UTType { UTType(filenameExtension: ext, conformingTo: .audio) ?? .audio }

    /// What the finished file must report about itself.
    var fileTypeID: AudioFileTypeID {
        switch self {
        case .mp3: return kAudioFileMP3Type
        case .m4a: return kAudioFileM4AType
        case .aac: return kAudioFileAAC_ADTSType
        case .wav: return kAudioFileWAVEType
        case .aiff: return kAudioFileAIFFType
        case .caf: return kAudioFileCAFType
        }
    }

    var codecID: AudioFormatID {
        switch self {
        case .mp3: return kAudioFormatMPEGLayer3
        case .m4a, .aac: return kAudioFormatMPEG4AAC
        case .wav, .aiff, .caf: return kAudioFormatLinearPCM
        }
    }

    /// Only bitrates the encoder really accepts for this combination.
    func bitrates(sampleRate: Double, channels: Int) -> [Int] {
        switch self {
        case .mp3: return [128, 192, 256, 320]
        case .m4a, .aac:
            if channels == 1 { return [64, 96, 128] }
            return sampleRate < 44_100 ? [96, 128, 192] : [96, 128, 192, 256, 320]
        case .wav, .aiff, .caf: return []
        }
    }
}
