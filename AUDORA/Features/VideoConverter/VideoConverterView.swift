import SwiftUI

struct VideoConverterView: View {
    let item: MediaItem
    @Environment(AppModel.self) private var app
    @State private var settings = ConversionSettings()
    @State private var name = ""
    @State private var range: ClosedRange<Double>?
    @State private var showsTrimmer = false
    @State private var ready = false

    private var length: Double { range.map { $0.upperBound - $0.lowerBound } ?? item.duration }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                MediaCard(item: item)
                NameField(name: $name, ext: "mp3")
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel("Bitrate (kbps)")
                    PillPicker(options: AudioFormat.mp3.bitrates(sampleRate: 44_100, channels: 2).map { ($0, "\($0)") },
                               selection: $settings.bitrate)
                    BitrateNote()
                }
                VStack(spacing: 0) {
                    Button { showsTrimmer = true } label: {
                        InfoRow(title: "Trim audio",
                                value: range.map { "\(Format.precise($0.lowerBound)) to \(Format.precise($0.upperBound))" } ?? "Full length",
                                showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("trimAudio")
                    Hairline()
                    InfoRow(title: "Estimated size", value: EstimatedSize.text(settings, item, length))
                }
                .padding(.horizontal, 16)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
                Button("Choose another format") { app.path = [.audio(item)] }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .screen()
        .navigationTitle("Video to MP3")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .bottomAction {
            Button("Convert to MP3") { app.convert(item, settings: settings, name: name, range: range) }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("convert")
        }
        .sheet(isPresented: $showsTrimmer) {
            NavigationStack { TrimEditor(item: item, initial: range) { range = $0 } }
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            settings = app.settings.newConversion(format: .mp3)
            name = app.outputName(for: item)
        }
    }
}

enum EstimatedSize {
    static func text(_ settings: ConversionSettings, _ item: MediaItem, _ seconds: Double) -> String {
        let resolved = settings.resolved(sourceRate: item.sampleRate, sourceChannels: item.channels)
        return Format.size(resolved.estimatedBytes(seconds: seconds, format: settings.format))
    }
}

struct BitrateNote: View {
    var body: some View {
        Text("A higher bitrate can’t bring back quality missing from the original.")
            .font(.footnote).foregroundStyle(Color.muted)
    }
}

/// Thumbnail, name and details of the chosen file.
struct MediaCard: View {
    let item: MediaItem
    @State private var image: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if item.hasVideo {
                Color.hero
                    .frame(height: 190)
                    .overlay {
                        if let image { Image(uiImage: image).resizable().scaledToFill() } else {
                            Image(systemName: "film").font(.largeTitle).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    .clipped()
                    .overlay(alignment: .bottomTrailing) {
                        Text(Format.clock(item.duration)).font(.footnote.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(.black.opacity(0.65), in: Capsule())
                            .padding(12)
                    }
                    .accessibilityElement()
                    .accessibilityLabel("Video preview, \(Format.clock(item.duration))")
            }
            HStack(spacing: 12) {
                if !item.hasVideo { FormatBadge(text: item.inputFormat) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.originalName).font(.headline).lineLimit(2)
                    Text(details).font(.footnote).foregroundStyle(Color.muted)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .task(id: item.id) { image = await ThumbnailCache.shared.thumbnail(for: item) }
    }

    private var details: String {
        [Format.size(item.fileSize), item.hasVideo ? item.videoSummary : Format.clock(item.duration), item.audioSummary]
            .compactMap { $0 }.joined(separator: ", ")
    }
}
