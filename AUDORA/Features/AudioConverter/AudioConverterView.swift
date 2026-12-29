import SwiftUI

struct AudioConverterView: View {
    @State var item: MediaItem?
    @Environment(AppModel.self) private var app
    @State private var settings = ConversionSettings()
    @State private var name = ""
    @State private var ready = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let item {
                    MediaCard(item: item)
                    Button("Choose a different file") { self.item = nil }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.vertical, -10)
                    FormatPicker(format: $settings.format)
                    NameField(name: $name, ext: settings.format.ext)
                    SettingsCard(settings: $settings, item: item)
                } else {
                    ChooseFile(message: "Convert between MP3, M4A, AAC, WAV, AIFF and CAF. Videos work too.") { select($0) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .screen()
        .navigationTitle("Audio Converter")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .bottomAction {
            if let item {
                Button("Convert to \(settings.format.name)") { app.convert(item, settings: settings, name: name) }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("convert")
            }
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            settings = app.settings.newConversion()
            if let item { name = app.outputName(for: item) }
        }
    }

    private func select(_ new: MediaItem) {
        item = new
        name = app.outputName(for: new)
    }
}

struct ChooseFile: View {
    let message: String
    let onChoose: (MediaItem) -> Void

    var body: some View {
        VStack(spacing: 4) {
            EmptyState(icon: "waveform.badge.plus", title: "Choose a file", message: message)
            ImportButtons { if let item = $0.first { onChoose(item) } }
        }
        .card(padding: 20, radius: 28)
    }
}

struct FormatPicker: View {
    @Binding var format: AudioFormat
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Convert to")
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(AudioFormat.allCases) { option in
                    let on = option == format
                    Button { format = option } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(option.name).font(.headline)
                            Text(option.detail).font(.caption).foregroundStyle(on ? .white : Color.muted)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(on ? .white : Color.ink)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                        .background(on ? Color.brand : Color.card, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("format-\(option.rawValue)")
                }
            }
        }
    }
}

/// Shows only the options the chosen format really has.
struct SettingsCard: View {
    @Binding var settings: ConversionSettings
    let item: MediaItem?

    private var resolved: ConversionSettings.Resolved {
        settings.resolved(sourceRate: item?.sampleRate ?? 48_000, sourceChannels: item?.channels ?? 2)
    }

    private var bitrate: Binding<Int> {
        Binding(get: { resolved.bitrate }, set: { settings.bitrate = $0 })
    }

    private var sampleRates: [(value: Double?, title: String)] {
        let keep = item.map { settings.format.isCompressed && !ConversionSettings.sampleRates.contains($0.sampleRate) } ?? false
        return [(nil, keep ? "Automatic" : "Same as original")] + ConversionSettings.sampleRates.map { ($0, Format.rate($0)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                if settings.format.isCompressed {
                    ChoiceRow(title: "Bitrate",
                              options: settings.format.bitrates(sampleRate: resolved.sampleRate, channels: resolved.channels)
                                .map { ($0, "\($0) kbps") }, selection: bitrate)
                    Hairline()
                    ChoiceRow(title: "Quality", options: EncodeQuality.allCases.map { ($0, $0.name) }, selection: $settings.quality)
                } else {
                    ChoiceRow(title: "Bit depth", options: [(16, "16-bit"), (24, "24-bit")], selection: $settings.bitDepth)
                }
                Hairline()
                ChoiceRow(title: "Sample rate", options: sampleRates, selection: $settings.sampleRate)
                Hairline()
                ChoiceRow(title: "Channels", options: ChannelChoice.allCases.map { ($0, $0.name) }, selection: $settings.channels)
                if let item {
                    Hairline()
                    InfoRow(title: "Output", value: "\(Format.rate(resolved.sampleRate)), \(Format.channels(resolved.channels).lowercased())")
                    Hairline()
                    InfoRow(title: "Estimated size", value: EstimatedSize.text(settings, item, item.duration))
                }
            }
            .padding(.horizontal, 16)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
            if settings.format.isCompressed { BitrateNote() }
        }
    }
}
