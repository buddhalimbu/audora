import PhotosUI
import SwiftUI

/// “From Photos” and “From Files”, used wherever a file can be chosen.
struct ImportButtons: View {
    var allowsMany = false
    var secondary = Color.heroButton
    let onReady: ([MediaItem]) -> Void

    @Environment(AppModel.self) private var app
    @State private var picks: [PhotosPickerItem] = []
    @State private var showsPhotos = false
    @State private var showsFiles = false

    var body: some View {
        HStack(spacing: 10) {
            Button("From Photos") { showsPhotos = true }
                .buttonStyle(PrimaryButtonStyle(height: 50))
                .accessibilityIdentifier("fromPhotos")
            Button("From Files") { showsFiles = true }
                .buttonStyle(PrimaryButtonStyle(fill: secondary, height: 50))
                .accessibilityIdentifier("fromFiles")
        }
        .photosPicker(isPresented: $showsPhotos, selection: $picks, maxSelectionCount: allowsMany ? 50 : 1,
                      matching: .videos, preferredItemEncoding: .current)
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: MediaImporter.contentTypes,
                      allowsMultipleSelection: allowsMany) { app.importFiles($0, then: onReady) }
        .onChange(of: picks) { _, new in
            guard !new.isEmpty else { return }
            picks = []
            app.importPhotos(new, then: onReady)
        }
    }
}
