import SwiftUI

struct BatchView: View {
    @Environment(AppModel.self) private var app
    @State private var items: [MediaItem] = []
    @State private var settings = ConversionSettings()
    @State private var ready = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 4) {
                    if items.isEmpty {
                        EmptyState(icon: "square.stack", title: "Add your files",
                                   message: "Choose several videos or audio files. They convert one after another.")
                    }
                    ImportButtons(allowsMany: true) { items.append(contentsOf: $0) }
                }
                .card(padding: 20, radius: 28)
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel(items.count == 1 ? "1 file" : "\(items.count) files")
                        VStack(spacing: 0) {
                            ForEach(items) { item in
                                row(item)
                                if item != items.last { Hairline() }
                            }
                        }
                        .card(padding: 0)
                    }
                    FormatPicker(format: $settings.format)
                    SettingsCard(settings: $settings, item: nil)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .screen()
        .navigationTitle("Batch Convert")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .bottomAction {
            if !items.isEmpty {
                Button(items.count == 1 ? "Convert 1 file" : "Convert \(items.count) files") { start() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .onAppear {
            if !ready { settings = app.settings.newConversion() }
            ready = true
        }
    }

    private func row(_ item: MediaItem) -> some View {
        HStack(spacing: 12) {
            FormatBadge(text: item.inputFormat)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.originalName).font(.callout.weight(.semibold)).lineLimit(1)
                Text("\(Format.size(item.fileSize)), \(Format.clock(item.duration))").font(.footnote).foregroundStyle(Color.muted)
            }
            Spacer()
            Button { items.removeAll { $0 == item } } label: {
                Image(systemName: "xmark").foregroundStyle(Color.muted).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Remove \(item.originalName)")
        }
        .padding(.leading, 14)
        .padding(.vertical, 10)
    }

    private func start() {
        app.queue.add(items.map { ConversionJob(item: $0, settings: settings, outputName: app.outputName(for: $0)) })
        items = []
        app.path = []
        app.tab = .conversions
    }
}
