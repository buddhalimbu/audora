import SwiftUI
import UniformTypeIdentifiers

/// Hands a finished file to the system “Save to Files” screen without loading it into memory.
struct AudioDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.audio] }
    static var writableContentTypes: [UTType] { AudioFormat.allCases.map(\.type) }
    let url: URL

    init(url: URL) { self.url = url }
    init(configuration: ReadConfiguration) throws { throw AudoraError.unsupportedMedia }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { try FileWrapper(url: url) }
}

extension View {
    func saveToFiles(_ file: Binding<LibraryFile?>) -> some View { modifier(SaveToFiles(file: file)) }
}

private struct SaveToFiles: ViewModifier {
    @Binding var file: LibraryFile?
    @State private var problem: AudoraError?

    func body(content: Content) -> some View {
        content
            .fileExporter(
                isPresented: Binding(get: { file != nil }, set: { if !$0 { file = nil } }),
                document: file.map { AudioDocument(url: $0.url) },
                contentType: file.map { UTType(filenameExtension: $0.ext, conformingTo: .audio) ?? .audio } ?? .audio,
                defaultFilename: file?.name
            ) { result in
                if case .failure(let error) = result {
                    let known = AudoraError.wrap(error)
                    if known != .cancelled { problem = known }
                }
                file = nil
            }
            .problemAlert($problem)
    }
}
