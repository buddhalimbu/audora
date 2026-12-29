import Foundation

enum Storage {
    /// Converted files. Also visible in the Files app under On My iPhone › AUDORA.
    static var library: URL { URL.documentsDirectory }
    private static var work: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Audora", isDirectory: true) }

    static func newWorkFolder() throws -> URL {
        let url = work.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Removes leftovers from an earlier run that was closed or stopped.
    static func purgeWork() { try? FileManager.default.removeItem(at: work) }

    static var free: Int64 {
        let values = try? library.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? .max
    }

    static func size(of url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func requireSpace(for bytes: Int64, free: Int64 = Storage.free) throws {
        let needed = bytes + 50_000_000
        if free < needed { throw AudoraError.insufficientStorage(needed: needed - free) }
    }
}

/// A private copy of an imported file. It deletes itself when nothing uses it any more.
final class TemporaryFile: @unchecked Sendable {
    let url: URL
    init(url: URL) { self.url = url }
    deinit { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}
