import XCTest
@testable import Audora

@MainActor
final class QueueTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryStore!
    private var history: HistoryStore!
    private var queue: ConversionQueue!

    override func setUp() async throws {
        folder = try Storage.newWorkFolder()
        library = LibraryStore(folder: folder)
        history = HistoryStore(inMemory: true)
        queue = ConversionQueue(history: history, library: library)
    }

    private func imported(_ name: String) async throws -> MediaItem {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Fixtures/\(name)", withExtension: nil))
        return try await MediaImporter.fromFiles(url)
    }

    private func waitForQueue() async throws {
        for _ in 0..<600 where !queue.active.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(queue.active.isEmpty, "Queue did not finish")
    }

    func testBatchSavesUniqueFilesAndHistory() async throws {
        var jobs: [ConversionJob] = []
        for name in ["clip.mp4", "clip.mov", "song.m4a", "voice.wav"] {
            jobs.append(ConversionJob(item: try await imported(name), settings: .init(bitrate: 192), outputName: "Same name"))
        }
        queue.add(jobs)
        XCTAssertEqual(jobs.filter { $0.state == .running }.count, 1, "Only one file converts at a time")
        try await waitForQueue()
        XCTAssertEqual(Set(library.files.map(\.fileName)),
                       ["Same name.mp3", "Same name 2.mp3", "Same name 3.mp3", "Same name 4.mp3"])
        XCTAssertEqual(history.records.count, 4)
        XCTAssertTrue(history.records.allSatisfy { $0.status == .completed })
        queue.clearCompleted()
        XCTAssertTrue(queue.jobs.isEmpty)
    }

    func testCancelAndRetry() async throws {
        let first = ConversionJob(item: try await imported("clip.mp4"), settings: .init(), outputName: "First")
        let second = ConversionJob(item: try await imported("clip.mov"), settings: .init(), outputName: "Second")
        queue.add([first, second])
        queue.cancel(second)
        queue.cancel(first)
        try await waitForQueue()
        XCTAssertEqual(first.state, .cancelled)
        XCTAssertEqual(second.state, .cancelled)
        XCTAssertTrue(library.files.isEmpty)
        queue.retry(second)
        try await waitForQueue()
        XCTAssertEqual(library.files.map(\.fileName), ["Second.mp3"])
        XCTAssertEqual(history.records.first { $0.id == second.id }?.status, .completed)
        XCTAssertEqual(history.records.first { $0.id == first.id }?.status, .cancelled)
    }

    func testPrivateCopyIsDeletedAfterSuccessAndOriginalStays() async throws {
        let original = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Fixtures/clip.mp4", withExtension: nil))
        var item: MediaItem? = try await MediaImporter.fromFiles(original)
        let copy = try XCTUnwrap(item?.url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        queue.add([ConversionJob(item: item!, settings: .init(), outputName: "x")])
        item = nil
        try await waitForQueue()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
    }

    func testRenameDeleteAndSort() async throws {
        queue.add([
            ConversionJob(item: try await imported("clip.mp4"), settings: .init(format: .wav), outputName: "Beta"),
            ConversionJob(item: try await imported("clip.mp4"), settings: .init(bitrate: 128), outputName: "Alpha"),
        ])
        try await waitForQueue()
        XCTAssertEqual(library.list(search: "", sort: .name).map(\.name), ["Alpha", "Beta"])
        XCTAssertEqual(library.list(search: "", sort: .size).map(\.name), ["Beta", "Alpha"])
        XCTAssertEqual(library.list(search: "alp", sort: .date).map(\.name), ["Alpha"])
        let alpha = try XCTUnwrap(library.file(named: "Alpha.mp3"))
        try library.rename(alpha, to: "Gamma/1")
        XCTAssertNotNil(library.file(named: "Gamma 1.mp3"))
        try library.delete(library.files)
        XCTAssertTrue(library.files.isEmpty)
    }

    func testPlayerOpensEveryFormat() async throws {
        let player = AudioPlayerService()
        queue.add(try await AudioFormat.allCases.asyncMap {
            ConversionJob(item: try await self.imported("clip.mp4"), settings: .init(format: $0), outputName: $0.name)
        })
        try await waitForQueue()
        for job in queue.jobs { if case .failed(let problem) = job.state { XCTFail("\(job.outputName): \(problem)") } }
        XCTAssertEqual(library.files.count, AudioFormat.allCases.count)
        for file in library.files {
            player.play(file, in: library.files)
            XCTAssertNil(player.problem, file.fileName)
            XCTAssertEqual(player.duration, 6, accuracy: 0.2, file.fileName)
            player.seek(to: 3)
            XCTAssertEqual(player.time, 3, accuracy: 0.2, file.fileName)
        }
        player.stop()
    }
}

private extension Sequence {
    func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        for element in self { result.append(try await transform(element)) }
        return result
    }
}
