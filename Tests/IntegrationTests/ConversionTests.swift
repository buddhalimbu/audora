import AudioToolbox
import AVFoundation
import XCTest
@testable import Audora

/// Converts real files and checks what the results contain.
final class ConversionTests: XCTestCase {
    private func fixture(_ name: String) throws -> URL {
        let bundle = Bundle(for: Self.self)
        return try XCTUnwrap(bundle.url(forResource: "Fixtures/\(name)", withExtension: nil), name)
    }

    private func item(_ name: String) async throws -> MediaItem {
        try await MediaInspector.inspect(try fixture(name), originalName: name, lease: nil)
    }

    /// Keeps results on the build machine so another tool can check them too.
    private func keep(_ url: URL, _ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/audora-out")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: target)
        try? FileManager.default.copyItem(at: url, to: target)
    }

    @discardableResult
    private func convert(_ name: String, _ settings: ConversionSettings, range: ClosedRange<Double>? = nil,
                         label: String) async throws -> OutputVerifier.Report {
        let output = try await ConversionEngine.convert(try await item(name), settings: settings, range: range) { _ in }
        keep(output, "\(label).\(settings.format.ext)")
        return try OutputVerifier.inspect(output)
    }

    func testVideosToMP3AtEveryBitrate() async throws {
        for name in ["clip.mp4", "clip.mov"] {
            for bitrate in [128, 192, 256, 320] {
                let report = try await convert(name, .init(format: .mp3, bitrate: bitrate), label: "\(name)-\(bitrate)")
                XCTAssertEqual(report.fileType, kAudioFileMP3Type)
                XCTAssertEqual(report.codec, kAudioFormatMPEGLayer3)
                XCTAssertEqual(report.sampleRate, 48_000)
                XCTAssertEqual(report.channels, 2)
                XCTAssertEqual(report.duration, 6, accuracy: 0.15)
            }
        }
    }

    func testMP3StartsWithMP3FrameNotMP4() async throws {
        let output = try await ConversionEngine.convert(try await item("clip.mp4"), settings: .init(), range: nil) { _ in }
        let bytes = [UInt8](try Data(contentsOf: output).prefix(8))
        XCTAssertEqual(bytes[0], 0xFF)
        XCTAssertEqual(bytes[1] & 0xE0, 0xE0)
    }

    func testAudioInputsToMP3() async throws {
        for name in ["song.m4a", "voice.wav", "song.mp3", "surround.mp4"] {
            let report = try await convert(name, .init(format: .mp3, bitrate: 192), label: "\(name)-mp3")
            XCTAssertEqual(report.codec, kAudioFormatMPEGLayer3, name)
            XCTAssertEqual(report.duration, 6, accuracy: 0.15, name)
        }
    }

    func testEveryOutputFormatRateAndChannelChoice() async throws {
        for format in AudioFormat.allCases {
            for rate in [nil] + ConversionSettings.sampleRates.map(Optional.some) {
                for channels in [ChannelChoice.mono, .stereo] {
                    let settings = ConversionSettings(format: format, bitrate: 320, sampleRate: rate, channels: channels)
                    let label = "\(format.rawValue)-\(rate.map { "\(Int($0))" } ?? "source")-\(channels.rawValue)"
                    let report = try await convert("clip.mp4", settings, label: label)
                    XCTAssertEqual(report.fileType, format.fileTypeID, label)
                    XCTAssertEqual(report.codec, format.codecID, label)
                    XCTAssertEqual(report.sampleRate, rate ?? 48_000, label)
                    XCTAssertEqual(report.channels, channels == .mono ? 1 : 2, label)
                }
            }
        }
    }

    func testEveryOfferedAACBitrate() async throws {
        for format in [AudioFormat.m4a, .aac] {
            for rate in ConversionSettings.sampleRates {
                for channels in [1, 2] {
                    for bitrate in format.bitrates(sampleRate: rate, channels: channels) {
                        for quality in EncodeQuality.allCases {
                            let settings = ConversionSettings(format: format, bitrate: bitrate, sampleRate: rate,
                                                              channels: channels == 1 ? .mono : .stereo, quality: quality)
                            _ = try await ConversionEngine.convert(
                                try await item("song.m4a"), settings: settings, range: 0...1) { _ in }
                        }
                    }
                }
            }
        }
    }

    func test24BitLossless() async throws {
        for format in [AudioFormat.wav, .aiff, .caf] {
            let report = try await convert("song.m4a", .init(format: format, bitDepth: 24), label: "24bit-\(format.rawValue)")
            XCTAssertEqual(report.codec, kAudioFormatLinearPCM)
        }
    }

    func testTrimmingIsExact() async throws {
        for format in AudioFormat.allCases {
            let report = try await convert("clip.mp4", .init(format: format), range: 1.5...4.0, label: "trim-\(format.rawValue)")
            XCTAssertEqual(report.duration, 2.5, accuracy: 0.1, format.name)
        }
    }

    func testVideoWithoutSoundIsRefused() async throws {
        await assertFails(.noAudioTrack) { _ = try await self.item("silent.mp4") }
    }

    func testDamagedAndUnknownFilesAreRefused() async throws {
        await assertFails(.invalidMedia) { _ = try await self.item("corrupt.mp4") }
        do {
            _ = try await item("clip.webm")
            XCTFail("WebM should not open")
        } catch {
            XCTAssertTrue([.unsupportedMedia, .invalidMedia].contains(AudoraError.wrap(error)), "\(error)")
        }
    }

    func testTruncatedVideoIsNotReportedAsSuccess() async throws {
        let whole = try Data(contentsOf: try fixture("clip.mp4"))
        let folder = try Storage.newWorkFolder()
        let cut = folder.appendingPathComponent("cut.mp4")
        try whole.prefix(whole.count / 2).write(to: cut)
        do {
            let item = try await MediaInspector.inspect(cut, originalName: "cut.mp4", lease: nil)
            _ = try await ConversionEngine.convert(item, settings: .init(), range: nil) { _ in }
            XCTFail("A cut file must not succeed")
        } catch {
            XCTAssertNotEqual(AudoraError.wrap(error), .cancelled)
        }
    }

    func testMissingFile() async throws {
        let real = try await item("clip.mp4")
        let gone = MediaItem(url: URL(fileURLWithPath: "/tmp/not-here.mp4"), originalName: "x.mp4", fileSize: 1,
                             duration: real.duration, audioCodec: "AAC", sampleRate: 48_000, channels: 2,
                             videoSize: nil, videoCodec: nil, lease: nil)
        await assertFails(.fileMissing) {
            _ = try await ConversionEngine.convert(gone, settings: .init(), range: nil) { _ in }
        }
    }

    /// Twenty minutes of stereo sound: about 230 MB of samples must not be held in memory.
    func testLongFileUsesLittleMemoryAndCanBeCancelled() async throws {
        let url = try Storage.newWorkFolder().appendingPathComponent("long.wav")
        try makeTone(url, minutes: 20)
        let long = try await MediaInspector.inspect(url, originalName: "long.wav", lease: nil)
        let before = memory()
        let peak = Peak()
        let output = try await ConversionEngine.convert(long, settings: .init(bitrate: 128, quality: .fast), range: nil) { _ in
            peak.note(self.memory())
        }
        XCTAssertEqual(try OutputVerifier.inspect(output).duration, 1200, accuracy: 0.2)
        print("AUDORA-MEMORY growth MB:", (peak.value - before) / 1_048_576)
        XCTAssertLessThan(peak.value - before, 80 * 1_048_576)

        let task = Task.detached { try await ConversionEngine.convert(long, settings: .init(), range: nil) { _ in } }
        try await Task.sleep(for: .milliseconds(200))
        task.cancel()
        await assertFails(.cancelled) { _ = try await task.value }
    }

    func testWaveform() async throws {
        let peaks = try await WaveformGenerator.peaks(for: try await item("clip.mp4"), bars: 70)
        XCTAssertEqual(peaks.count, 70)
        XCTAssertEqual(peaks.max(), 1)
        XCTAssertGreaterThan(peaks[35], 0.5)
    }

    // MARK: Helpers

    private final class Peak: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var value: Int64 = 0
        func note(_ new: Int64) { lock.withLock { value = max(value, new) } }
    }

    private func memory() -> Int64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int64(info.phys_footprint) : 0
    }

    private func makeTone(_ url: URL, minutes: Int) throws {
        let settings = ConversionSettings(format: .wav)
        let encoder = try EncoderFactory.make(url: url, settings: settings,
                                              resolved: settings.resolved(sourceRate: 48_000, sourceChannels: 2))
        var second = [Float](repeating: 0, count: 96_000)
        for i in 0..<48_000 {
            let value = 0.4 * sin(Float(i) * 440 * 2 * .pi / 48_000)
            second[i * 2] = value
            second[i * 2 + 1] = value
        }
        for _ in 0..<(minutes * 60) { try encoder.write(second, frames: 48_000) }
        try encoder.finish()
    }

    private func assertFails(_ expected: AudoraError, _ work: () async throws -> Void,
                             file: StaticString = #filePath, line: UInt = #line) async {
        do {
            try await work()
            XCTFail("Expected \(expected)", file: file, line: line)
        } catch { XCTAssertEqual(AudoraError.wrap(error), expected, file: file, line: line) }
    }
}
