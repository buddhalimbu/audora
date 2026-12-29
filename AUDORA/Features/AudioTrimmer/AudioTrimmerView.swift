import SwiftUI

/// The trimmer tool: choose a file, select a part, export it.
struct AudioTrimmerView: View {
    @State var item: MediaItem?

    var body: some View {
        Group {
            if let item {
                TrimExport(item: item) { self.item = nil }.id(item.id)
            } else {
                ScrollView {
                    ChooseFile(message: "Pick a song, recording or video and keep only the part you want.") { item = $0 }
                        .padding(20)
                }
            }
        }
        .screen()
        .navigationTitle("Audio Trimmer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

private struct TrimExport: View {
    let item: MediaItem
    let onChange: () -> Void
    @Environment(AppModel.self) private var app
    @State private var start = 0.0
    @State private var end: Double
    @State private var showsExport = false

    init(item: MediaItem, onChange: @escaping () -> Void) {
        self.item = item
        self.onChange = onChange
        _end = State(initialValue: item.duration)
    }

    var body: some View {
        ScrollView {
            TrimControls(item: item, start: $start, end: $end).padding(20)
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Change file", action: onChange) } }
        .bottomAction {
            Button("Export selection") { showsExport = true }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("exportSelection")
        }
        .sheet(isPresented: $showsExport) {
            ExportOptions(item: item, length: end - start) { settings, name in
                showsExport = false
                let range = start...end
                Task {
                    // Let this sheet close before the progress sheet opens.
                    try? await Task.sleep(for: .milliseconds(450))
                    app.convert(item, settings: settings, name: name, range: range)
                }
            }
        }
    }
}

private struct ExportOptions: View {
    let item: MediaItem
    let length: Double
    let onExport: (ConversionSettings, String) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var settings = ConversionSettings()
    @State private var name = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    FormatPicker(format: $settings.format)
                    NameField(name: $name, ext: settings.format.ext)
                    SettingsCard(settings: $settings, item: nil)
                    InfoRow(title: "Estimated size", value: EstimatedSize.text(settings, item, length))
                }
                .padding(20)
            }
            .screen()
            .navigationTitle("Export selection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .bottomAction {
                Button("Export \(settings.format.name)") { onExport(settings, name) }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("exportConfirm")
            }
        }
        .onAppear {
            settings = app.settings.newConversion()
            name = "\(app.outputName(for: item)) clip"
        }
    }
}

/// Used by the video converter to choose a part before converting.
struct TrimEditor: View {
    let item: MediaItem
    let onDone: (ClosedRange<Double>?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var start: Double
    @State private var end: Double

    init(item: MediaItem, initial: ClosedRange<Double>?, onDone: @escaping (ClosedRange<Double>?) -> Void) {
        self.item = item
        self.onDone = onDone
        _start = State(initialValue: initial?.lowerBound ?? 0)
        _end = State(initialValue: initial?.upperBound ?? item.duration)
    }

    var body: some View {
        ScrollView { TrimControls(item: item, start: $start, end: $end).padding(20) }
            .screen()
            .navigationTitle("Trim audio")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        let whole = start < 0.05 && end > item.duration - 0.05
                        onDone(whole ? nil : start...end)
                        dismiss()
                    }
                }
            }
    }
}
