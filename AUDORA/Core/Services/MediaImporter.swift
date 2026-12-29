import CoreTransferable
import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A video handed over by the Photos picker, copied into a private folder.
struct PickedVideo: Transferable {
    let file: TemporaryFile

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            PickedVideo(file: try MediaImporter.copy(received.file))
        }
    }
}

enum MediaImporter {
    static let contentTypes: [UTType] = [.movie, .audio]
    static let audioTypes: [UTType] = [.audio, .movie]

    static func fromPhotos(_ item: PhotosPickerItem) async throws -> MediaItem {
        let picked: PickedVideo?
        do { picked = try await item.loadTransferable(type: PickedVideo.self) } catch {
            let known = AudoraError.wrap(error)
            if case .insufficientStorage = known { throw known }
            throw error is CancellationError ? AudoraError.cancelled : AudoraError.photoUnavailable
        }
        guard let picked else { throw AudoraError.photoUnavailable }
        try Task.checkCancellation()
        return try await MediaInspector.inspect(
            picked.file.url, originalName: picked.file.url.lastPathComponent, lease: picked.file)
    }

    static func fromFiles(_ url: URL) async throws -> MediaItem {
        let file = try await Task.detached(priority: .userInitiated) { () -> TemporaryFile in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            var coordination: NSError?
            var result: Result<TemporaryFile, Error> = .failure(AudoraError.fileAccess)
            // Coordinated reading also downloads files kept in iCloud Drive.
            NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordination) { ready in
                result = Result { try copy(ready) }
            }
            if let coordination { throw AudoraError.wrap(coordination) }
            return try result.get()
        }.value
        try Task.checkCancellation()
        return try await MediaInspector.inspect(file.url, originalName: url.lastPathComponent, lease: file)
    }

    /// The original is only read, never moved or changed.
    static func copy(_ source: URL) throws -> TemporaryFile {
        do {
            try Storage.requireSpace(for: Storage.size(of: source))
            let target = try Storage.newWorkFolder().appendingPathComponent(source.lastPathComponent)
            let file = TemporaryFile(url: target)
            try FileManager.default.copyItem(at: source, to: target)
            return file
        } catch { throw AudoraError.wrap(error) }
    }
}
