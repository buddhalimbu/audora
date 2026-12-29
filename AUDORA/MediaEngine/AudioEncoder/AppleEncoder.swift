import AudioToolbox
import Foundation

/// M4A, AAC, WAV, AIFF and CAF through Core Audio.
final class AppleEncoder: AudioFileEncoder {
    private var file: ExtAudioFileRef?
    private let channels: Int
    private let format: AudioFormat

    init(url: URL, format: AudioFormat, resolved: ConversionSettings.Resolved, quality: EncodeQuality) throws {
        self.format = format
        channels = resolved.channels
        var target = Self.description(format, resolved)
        let created = ExtAudioFileCreateWithURL(
            url as CFURL, format.fileTypeID, &target, nil, AudioFileFlags.eraseFile.rawValue, &file)
        guard created == noErr, let file else {
            Self.log("create", created, format, resolved)
            throw AudoraError.encoderUnavailable(format.name)
        }

        if format.isCompressed {
            // The software codec keeps working in the background and next to playback.
            var codec = kAppleSoftwareAudioCodecManufacturer
            ExtAudioFileSetProperty(file, kExtAudioFileProperty_CodecManufacturer, 4, &codec)
        }
        let bytes = UInt32(channels * 4)
        var client = AudioStreamBasicDescription(
            mSampleRate: resolved.sampleRate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: bytes, mFramesPerPacket: 1, mBytesPerFrame: bytes,
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
        try check("client format", ExtAudioFileSetProperty(
            file, kExtAudioFileProperty_ClientDataFormat,
            UInt32(MemoryLayout<AudioStreamBasicDescription>.size), &client), resolved)
        if format.isCompressed { try setBitrate(resolved, quality: quality, on: file) }
    }

    deinit { if let file { ExtAudioFileDispose(file) } }

    func write(_ samples: UnsafePointer<Float>, frames: Int) throws {
        guard let file else { return }
        var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(
            mNumberChannels: UInt32(channels), mDataByteSize: UInt32(frames * channels * 4),
            mData: UnsafeMutableRawPointer(mutating: samples)))
        let status = ExtAudioFileWrite(file, UInt32(frames), &list)
        guard status == noErr else { throw AudoraError.exportFailed("The \(format.name) encoder reported error \(status).") }
    }

    func finish() throws {
        guard let open = file else { return }
        file = nil
        guard ExtAudioFileDispose(open) == noErr else {
            throw AudoraError.exportFailed("The \(format.name) file couldn’t be finished.")
        }
    }

    private func check(_ step: String, _ status: OSStatus, _ resolved: ConversionSettings.Resolved) throws {
        guard status != noErr else { return }
        Self.log(step, status, format, resolved)
        throw AudoraError.encoderUnavailable(format.name)
    }

    private static func log(_ step: String, _ status: OSStatus, _ format: AudioFormat, _ r: ConversionSettings.Resolved) {
        #if DEBUG
        print("AUDORA-ENCODER \(format.name) \(step) failed: \(status), \(r)")
        #endif
    }

    private func setBitrate(_ resolved: ConversionSettings.Resolved, quality: EncodeQuality, on file: ExtAudioFileRef) throws {
        var converter: AudioConverterRef?
        var size = UInt32(MemoryLayout<AudioConverterRef?>.size)
        try check("converter", ExtAudioFileGetProperty(file, kExtAudioFileProperty_AudioConverter, &size, &converter), resolved)
        guard let converter else { throw AudoraError.encoderUnavailable(format.name) }
        var level: UInt32
        switch quality {
        case .fast: level = UInt32(kAudioConverterQuality_Low)
        case .balanced: level = UInt32(kAudioConverterQuality_Medium)
        case .best: level = UInt32(kAudioConverterQuality_High)
        }
        AudioConverterSetProperty(converter, kAudioConverterCodecQuality, 4, &level)
        var bits = UInt32(resolved.bitrate * 1000)
        try check("bitrate", AudioConverterSetProperty(converter, kAudioConverterEncodeBitRate, 4, &bits), resolved)
        // Tells the file that the converter’s settings changed.
        var config: CFArray?
        try check("config", withUnsafePointer(to: &config) {
            ExtAudioFileSetProperty(file, kExtAudioFileProperty_ConverterConfig,
                                    UInt32(MemoryLayout<CFArray?>.size), $0)
        }, resolved)
    }

    private static func description(_ format: AudioFormat, _ r: ConversionSettings.Resolved) -> AudioStreamBasicDescription {
        if format.isCompressed {
            return AudioStreamBasicDescription(
                mSampleRate: r.sampleRate, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0,
                mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0,
                mChannelsPerFrame: UInt32(r.channels), mBitsPerChannel: 0, mReserved: 0)
        }
        var flags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked
        if format == .aiff { flags |= kAudioFormatFlagIsBigEndian }
        let bytes = UInt32(r.channels * r.bitDepth / 8)
        return AudioStreamBasicDescription(
            mSampleRate: r.sampleRate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags,
            mBytesPerPacket: bytes, mFramesPerPacket: 1, mBytesPerFrame: bytes,
            mChannelsPerFrame: UInt32(r.channels), mBitsPerChannel: UInt32(r.bitDepth), mReserved: 0)
    }
}
