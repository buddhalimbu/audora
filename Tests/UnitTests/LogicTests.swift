import XCTest
@testable import Audora

final class LogicTests: XCTestCase {
    func testTimes() {
        XCTAssertEqual(Format.clock(252), "4:12")
        XCTAssertEqual(Format.clock(3729), "1:02:09")
        XCTAssertEqual(Format.clock(.nan), "0:00")
        XCTAssertEqual(Format.precise(87.4), "1:27.4")
        XCTAssertEqual(Format.precise(59.97), "1:00.0")
        XCTAssertEqual(Format.seconds(from: "1:27.4"), 87.4)
        XCTAssertEqual(Format.seconds(from: "1:02:09"), 3729)
        XCTAssertEqual(Format.seconds(from: "87,5"), 87.5)
        XCTAssertNil(Format.seconds(from: "abc"))
        XCTAssertNil(Format.seconds(from: "1::2"))
    }

    func testNames() throws {
        XCTAssertEqual(FileNaming.sanitize("a/b:c"), "a b c")
        XCTAssertEqual(FileNaming.sanitize("  "), "Audio")
        XCTAssertEqual(FileNaming.sanitize("..hidden"), "hidden")
        XCTAssertEqual(FileNaming.sanitize("नेपाली गीत"), "नेपाली गीत")
        XCTAssertLessThanOrEqual(FileNaming.sanitize(String(repeating: "ग", count: 300)).utf8.count, 200)
        let folder = try Storage.newWorkFolder()
        try Data().write(to: folder.appendingPathComponent("Song.mp3"))
        XCTAssertEqual(FileNaming.uniqueURL(in: folder, name: "Song", ext: "mp3").lastPathComponent, "Song 2.mp3")
    }

    func testOnlyValidSettingsReachTheEncoder() {
        var settings = ConversionSettings(format: .mp3, bitrate: 320)
        XCTAssertEqual(settings.resolved(sourceRate: 22_050, sourceChannels: 6),
                       .init(sampleRate: 44_100, channels: 2, bitrate: 320, bitDepth: 16))
        XCTAssertEqual(settings.resolved(sourceRate: 96_000, sourceChannels: 1).sampleRate, 48_000)
        settings.format = .m4a
        settings.channels = .mono
        let mono = settings.resolved(sourceRate: 48_000, sourceChannels: 2)
        XCTAssertEqual(mono.bitrate, AudioFormat.m4a.bitrates(sampleRate: 48_000, channels: 1).last)
        XCTAssertTrue(AudioFormat.m4a.bitrates(sampleRate: 44_100, channels: 2).contains(256))
        settings.format = .wav
        XCTAssertEqual(settings.resolved(sourceRate: 96_000, sourceChannels: 2).sampleRate, 96_000)
    }

    func testLowStorageIsReported() {
        XCTAssertThrowsError(try Storage.requireSpace(for: 1_000_000_000, free: 10_000_000)) {
            guard case .insufficientStorage = AudoraError.wrap($0) else { return XCTFail("\($0)") }
        }
        XCTAssertNoThrow(try Storage.requireSpace(for: 1_000, free: 100_000_000))
    }

    func testEveryErrorHasAMessage() {
        let all: [AudoraError] = [.unsupportedMedia, .invalidMedia, .noAudioTrack, .protectedMedia, .encoderUnavailable("MP3"),
                                  .exportFailed("x"), .verificationFailed("MP3"), .insufficientStorage(needed: 1),
                                  .fileTooLarge("WAV"), .fileAccess, .photoUnavailable, .fileMissing, .nameInUse, .interrupted, .cancelled]
        for error in all {
            XCTAssertFalse(error.title.isEmpty)
            XCTAssertFalse(error.errorDescription?.isEmpty ?? true)
        }
    }

    @MainActor func testSettingsAreRemembered() {
        let name = "test-\(UUID())"
        let store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        let first = AppSettings(store: store)
        first.format = .wav
        first.bitrate = 192
        first.naming = .tagged
        let second = AppSettings(store: store)
        XCTAssertEqual(second.format, .wav)
        XCTAssertEqual(second.bitrate, 192)
        XCTAssertEqual(second.naming.apply(to: "Song"), "Song AUDORA")
    }

    func testEncoderVersion() { XCTAssertEqual(MP3Encoder.version, "3.100") }
}
