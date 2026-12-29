import Foundation
import LAMEEncoder

/// Real MP3 encoding with LAME (constant bitrate).
final class MP3Encoder: AudioFileEncoder {
    private let lame: OpaquePointer
    private let handle: FileHandle
    private let channels: Int
    private var buffer: [UInt8] = []
    private var closed = false

    static var version: String { String(cString: get_lame_version()) }

    init(url: URL, resolved: ConversionSettings.Resolved, quality: EncodeQuality) throws {
        guard let lame = lame_init() else { throw AudoraError.encoderUnavailable("MP3") }
        lame_set_in_samplerate(lame, Int32(resolved.sampleRate))
        lame_set_out_samplerate(lame, Int32(resolved.sampleRate))
        lame_set_num_channels(lame, Int32(resolved.channels))
        lame_set_mode(lame, resolved.channels == 1 ? MONO : JOINT_STEREO)
        lame_set_VBR(lame, vbr_off)
        lame_set_brate(lame, Int32(resolved.bitrate))
        lame_set_quality(lame, quality.lame)
        lame_set_bWriteVbrTag(lame, 1)
        // Refuse rather than silently write a different bitrate.
        guard lame_init_params(lame) >= 0, lame_get_brate(lame) == Int32(resolved.bitrate) else {
            lame_close(lame)
            throw AudoraError.encoderUnavailable("MP3")
        }
        do {
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw AudoraError.fileAccess }
            handle = try FileHandle(forWritingTo: url)
        } catch {
            lame_close(lame)
            throw AudoraError.wrap(error)
        }
        self.lame = lame
        self.channels = resolved.channels
    }

    deinit {
        lame_close(lame)
        if !closed { try? handle.close() }
    }

    func write(_ samples: UnsafePointer<Float>, frames: Int) throws {
        // LAME’s documented worst case is 1.25 × samples + 7200 bytes.
        let needed = frames * 5 / 4 + 7200
        if buffer.count < needed { buffer = [UInt8](repeating: 0, count: needed) }
        let size = Int32(buffer.count)
        let written = channels == 1
            ? lame_encode_buffer_ieee_float(lame, samples, samples, Int32(frames), &buffer, size)
            : lame_encode_buffer_interleaved_ieee_float(lame, samples, Int32(frames), &buffer, size)
        guard written >= 0 else { throw AudoraError.exportFailed("The MP3 encoder reported error \(written).") }
        try append(Int(written))
    }

    func finish() throws {
        if buffer.count < 7200 { buffer = [UInt8](repeating: 0, count: 7200) }
        let written = lame_encode_flush(lame, &buffer, Int32(buffer.count))
        guard written >= 0 else { throw AudoraError.exportFailed("The MP3 encoder couldn’t finish the file.") }
        try append(Int(written))
        // The first frame stores the exact length, so players show the right time.
        let tag = lame_get_lametag_frame(lame, &buffer, buffer.count)
        do {
            if tag > 0, tag <= buffer.count {
                try handle.seek(toOffset: 0)
                try handle.write(contentsOf: buffer[0..<tag])
            }
            try handle.close()
            closed = true
        } catch { throw AudoraError.wrap(error) }
    }

    private func append(_ count: Int) throws {
        guard count > 0 else { return }
        do { try handle.write(contentsOf: buffer[0..<count]) } catch { throw AudoraError.wrap(error) }
    }
}
