import AudioToolbox
import Foundation

/// Opens a finished file again and checks what it really contains, not its extension.
enum OutputVerifier {
    struct Report: Equatable {
        var fileType: AudioFileTypeID
        var codec: AudioFormatID
        var sampleRate: Double
        var channels: Int
        var duration: Double
    }

    static func inspect(_ url: URL) throws -> Report {
        var file: AudioFileID?
        guard AudioFileOpenURL(url as CFURL, .readPermission, 0, &file) == noErr, let file else {
            throw AudoraError.invalidMedia
        }
        defer { AudioFileClose(file) }
        func read<T>(_ property: AudioFilePropertyID, _ value: T) throws -> T {
            var value = value
            var size = UInt32(MemoryLayout<T>.size)
            let status = withUnsafeMutablePointer(to: &value) { AudioFileGetProperty(file, property, &size, $0) }
            guard status == noErr else { throw AudoraError.invalidMedia }
            return value
        }
        let type = try read(kAudioFilePropertyFileFormat, AudioFileTypeID(0))
        let format = try read(kAudioFilePropertyDataFormat, AudioStreamBasicDescription())
        var duration = try read(kAudioFilePropertyEstimatedDuration, Float64(0))
        // Counting packets is exact. The estimate can be far off for raw AAC.
        if format.mFramesPerPacket > 1, format.mSampleRate > 0,
           let packets = try? read(kAudioFilePropertyAudioDataPacketCount, UInt64(0)), packets > 0 {
            duration = Double(packets) * Double(format.mFramesPerPacket) / format.mSampleRate
        }
        return Report(fileType: type, codec: format.mFormatID, sampleRate: format.mSampleRate,
                      channels: Int(format.mChannelsPerFrame), duration: duration)
    }

    static func verify(_ url: URL, format: AudioFormat, resolved: ConversionSettings.Resolved, expected: Double) throws {
        guard let report = try? inspect(url),
              report.fileType == format.fileTypeID,
              report.codec == format.codecID,
              report.sampleRate == resolved.sampleRate,
              report.channels == resolved.channels,
              abs(report.duration - expected) <= max(0.3, expected * 0.02)
        else { throw AudoraError.verificationFailed(format.name) }
    }
}
