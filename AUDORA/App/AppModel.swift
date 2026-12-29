import Observation
import PhotosUI
import SwiftUI

enum AppTab: Hashable { case home, conversions, files, settings }

enum Route: Hashable {
    case video(MediaItem)
    case audio(MediaItem?)
    case trimmer(MediaItem?)
    case batch
}

/// Ties the services together and owns navigation.
@MainActor
@Observable
final class AppModel {
    let settings = AppSettings()
    let history: HistoryStore
    let library: LibraryStore
    let queue: ConversionQueue
    let player = AudioPlayerService()

    var tab = AppTab.home
    var path: [Route] = []
    var shownJob: ConversionJob?
    var showsPlayer = false
    var problem: AudoraError?
    private(set) var isImporting = false
    @ObservationIgnored private var importTask: Task<Void, Never>?

    init() {
        Storage.purgeWork()
        history = HistoryStore()
        library = LibraryStore()
        queue = ConversionQueue(history: history, library: library)
    }

    // MARK: Importing

    func importPhotos(_ items: [PhotosPickerItem], then use: @escaping ([MediaItem]) -> Void) {
        load(items, with: MediaImporter.fromPhotos, then: use)
    }

    func importFiles(_ result: Result<[URL], Error>, then use: @escaping ([MediaItem]) -> Void) {
        switch result {
        case .success(let urls): load(urls, with: MediaImporter.fromFiles, then: use)
        case .failure(let error):
            let known = AudoraError.wrap(error)
            if known != .cancelled { problem = known }
        }
    }

    func cancelImport() {
        importTask?.cancel()
        importTask = nil
        isImporting = false
    }

    private func load<Source>(_ sources: [Source], with read: @escaping (Source) async throws -> MediaItem,
                              then use: @escaping ([MediaItem]) -> Void) {
        guard !sources.isEmpty else { return }
        cancelImport()
        isImporting = true
        importTask = Task {
            var ready: [MediaItem] = []
            var failure: AudoraError?
            for source in sources {
                do { ready.append(try await read(source)) } catch { failure = AudoraError.wrap(error) }
                if Task.isCancelled { return }
            }
            isImporting = false
            importTask = nil
            if !ready.isEmpty { use(ready) }
            if let failure, failure != .cancelled { problem = failure }
        }
    }

    /// Opened from Files or the share sheet with “Open in AUDORA”.
    func open(_ url: URL) {
        guard url.isFileURL else { return }
        importFiles(.success([url])) { items in
            guard let item = items.first else { return }
            self.show(item.hasVideo ? .video(item) : .audio(item))
        }
    }

    func show(_ route: Route) {
        showsPlayer = false
        tab = .home
        path = [route]
    }

    // MARK: Converting

    func convert(_ item: MediaItem, settings: ConversionSettings, name: String, range: ClosedRange<Double>? = nil) {
        let job = ConversionJob(item: item, settings: settings, outputName: name, range: range)
        shownJob = job
        queue.add([job])
    }

    func outputName(for item: MediaItem) -> String { settings.naming.apply(to: item.baseName) }

    // MARK: Library

    func play(_ url: URL, in list: [LibraryFile]? = nil) {
        guard let file = library.files.first(where: { $0.url == url }) else {
            library.refresh()
            problem = .fileMissing
            return
        }
        player.play(file, in: list ?? library.files)
        showsPlayer = player.current != nil
    }

    func reuse(_ file: LibraryFile, trim: Bool) {
        isImporting = true
        Task {
            defer { isImporting = false }
            do {
                let item = try await MediaInspector.inspect(file.url, originalName: file.fileName, lease: nil)
                show(trim ? .trimmer(item) : .audio(item))
            } catch { problem = AudoraError.wrap(error) }
        }
    }

    func rename(_ file: LibraryFile, to name: String) {
        do {
            let url = try library.rename(file, to: name)
            history.renamed(from: file.fileName, to: url.lastPathComponent)
            player.fileRenamed(from: file.url, to: library.files.first { $0.url == url })
        } catch { problem = AudoraError.wrap(error) }
    }

    func delete(_ files: [LibraryFile]) {
        player.filesDeleted(Set(files.map(\.url)))
        do { try library.delete(files) } catch { problem = AudoraError.wrap(error) }
    }
}
