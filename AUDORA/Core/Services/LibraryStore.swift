import AVFoundation
import Observation

struct LibraryFile: Identifiable, Hashable, Sendable {
    let url: URL
    let size: Int64
    let date: Date
    var duration: Double?

    var id: URL { url }
    var fileName: String { url.lastPathComponent }
    var name: String { url.deletingPathExtension().lastPathComponent }
    var ext: String { url.pathExtension }
    var badge: String { ext.uppercased() }

    var summary: String {
        [Format.size(size), duration.map(Format.clock), Format.day(date)].compactMap { $0 }.joined(separator: ", ")
    }
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case date, name, size
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

/// The converted files, read straight from the app’s folder so the list is always true.
@MainActor
@Observable
final class LibraryStore {
    private(set) var files: [LibraryFile] = []
    let folder: URL
    @ObservationIgnored private var durations: [String: Double] = [:]
    private static let extensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "caf"]

    init(folder: URL = Storage.library) {
        self.folder = folder
        refresh()
    }

    var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }

    func refresh() {
        let keys: [URLResourceKey] = [.fileSizeKey, .creationDateKey, .isRegularFileKey]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)) ?? []
        files = urls.compactMap { url in
            guard Self.extensions.contains(url.pathExtension.lowercased()),
                  let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true
            else { return nil }
            let file = LibraryFile(url: url.standardizedFileURL, size: Int64(values.fileSize ?? 0),
                                   date: values.creationDate ?? .distantPast)
            var copy = file
            copy.duration = durations[Self.key(file)]
            return copy
        }.sorted { $0.date > $1.date }
        loadDurations()
    }

    func list(search: String, sort: LibrarySort) -> [LibraryFile] {
        let query = search.trimmingCharacters(in: .whitespaces)
        let found = query.isEmpty ? files : files.filter { $0.fileName.localizedStandardContains(query) }
        switch sort {
        case .date: return found.sorted { $0.date > $1.date }
        case .name: return found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .size: return found.sorted { $0.size > $1.size }
        }
    }

    func file(named name: String) -> LibraryFile? { files.first { $0.fileName == name } }

    /// Moves a finished conversion into the library.
    func adopt(_ temporary: URL, name: String, ext: String) throws -> URL {
        let target = FileNaming.uniqueURL(in: folder, name: name, ext: ext)
        do {
            try FileManager.default.moveItem(at: temporary, to: target)
            try? FileManager.default.setAttributes([.creationDate: Date.now], ofItemAtPath: target.path)
        } catch { throw AudoraError.wrap(error) }
        try? FileManager.default.removeItem(at: temporary.deletingLastPathComponent())
        refresh()
        return target.standardizedFileURL
    }

    @discardableResult
    func rename(_ file: LibraryFile, to newName: String) throws -> URL {
        let target = folder.appendingPathComponent("\(FileNaming.sanitize(newName)).\(file.ext)").standardizedFileURL
        if target == file.url { return target }
        let onlyCase = target.path.lowercased() == file.url.path.lowercased()
        if !onlyCase, FileManager.default.fileExists(atPath: target.path) { throw AudoraError.nameInUse }
        do { try FileManager.default.moveItem(at: file.url, to: target) } catch { throw AudoraError.wrap(error) }
        refresh()
        return target
    }

    func delete(_ targets: [LibraryFile]) throws {
        defer { refresh() }
        for file in targets {
            do { try FileManager.default.removeItem(at: file.url) } catch { throw AudoraError.wrap(error) }
        }
    }

    private static func key(_ file: LibraryFile) -> String {
        "\(file.fileName)|\(file.size)|\(file.date.timeIntervalSince1970)"
    }

    private func loadDurations() {
        let missing = files.filter { $0.duration == nil }
        guard !missing.isEmpty else { return }
        Task {
            for file in missing {
                guard let time = try? await MediaInspector.asset(file.url).load(.duration), time.seconds.isFinite else { continue }
                durations[Self.key(file)] = time.seconds
                if let index = files.firstIndex(where: { $0.url == file.url }) { files[index].duration = time.seconds }
            }
        }
    }
}
