import AudioToolbox
import Foundation

/// Asks Apple’s AAC encoder which bitrates it accepts, so the app never offers one that fails.
enum AACCapabilities {
    private struct Key: Hashable { let rate: Double; let channels: Int }
    private static let lock = NSLock()
    private static var known: [Key: [Int]] = [:]

    static func bitrates(sampleRate: Double, channels: Int) -> [Int] {
        let key = Key(rate: sampleRate, channels: channels)
        lock.lock()
        defer { lock.unlock() }
        if let hit = known[key] { return hit }
        let ranges = ask(sampleRate, channels)
        let found = [64, 96, 128, 160, 192, 256, 320].filter { kbps in
            ranges.contains { $0.mMinimum <= Double(kbps * 1000) && Double(kbps * 1000) <= $0.mMaximum }
        }
        let result = found.isEmpty ? [channels == 1 ? 64 : 128] : found
        known[key] = result
        return result
    }

    private static func ask(_ rate: Double, _ channels: Int) -> [AudioValueRange] {
        let bytes = UInt32(channels * 4)
        var source = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: bytes, mFramesPerPacket: 1, mBytesPerFrame: bytes,
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
        var target = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0,
            mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0,
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 0, mReserved: 0)
        var codec = AudioClassDescription(
            mType: kAudioEncoderComponentType, mSubType: kAudioFormatMPEG4AAC,
            mManufacturer: kAppleSoftwareAudioCodecManufacturer)
        var converter: AudioConverterRef?
        guard AudioConverterNewSpecific(&source, &target, 1, &codec, &converter) == noErr, let converter else { return [] }
        defer { AudioConverterDispose(converter) }
        var size: UInt32 = 0
        guard AudioConverterGetPropertyInfo(converter, kAudioConverterApplicableEncodeBitRates, &size, nil) == noErr else { return [] }
        var ranges = [AudioValueRange](repeating: .init(), count: Int(size) / MemoryLayout<AudioValueRange>.stride)
        guard !ranges.isEmpty,
              AudioConverterGetProperty(converter, kAudioConverterApplicableEncodeBitRates, &size, &ranges) == noErr else { return [] }
        #if DEBUG
        print("AUDORA-AAC \(Int(rate)) Hz, \(channels) ch:", ranges.map { Int($0.mMaximum / 1000) })
        #endif
        return ranges
    }
}
