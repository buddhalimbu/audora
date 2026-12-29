import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var confirmsClear = false

    var body: some View {
        @Bindable var settings = app.settings
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                group("Appearance") {
                    PillPicker(options: Appearance.allCases.map { ($0, $0.name) }, selection: $settings.appearance)
                }
                group("New conversions") {
                    VStack(spacing: 0) {
                        ChoiceRow(title: "Default format", options: AudioFormat.allCases.map { ($0, $0.name) }, selection: $settings.format)
                        Hairline()
                        ChoiceRow(title: "Default bitrate", options: [128, 192, 256, 320].map { ($0, "\($0) kbps") }, selection: $settings.bitrate)
                        Hairline()
                        ChoiceRow(title: "Output quality", options: EncodeQuality.allCases.map { ($0, $0.name) }, selection: $settings.quality)
                        Hairline()
                        ChoiceRow(title: "File naming", options: NamingRule.allCases.map { ($0, $0.name) }, selection: $settings.naming)
                    }
                    .rows()
                    Text("Best quality takes a little longer to encode. The file size stays the same.")
                        .font(.footnote).foregroundStyle(Color.muted)
                }
                group("Storage and privacy") {
                    VStack(spacing: 0) {
                        InfoRow(title: "Converted files", value: "\(app.library.files.count), \(Format.size(app.library.totalSize))")
                        Hairline()
                        InfoRow(title: "Free on iPhone", value: Storage.free == .max ? "Unknown" : Format.size(Storage.free))
                        Hairline()
                        link("Privacy", "Stays on this iPhone") { PrivacyView() }
                        Hairline()
                        Button { confirmsClear = true } label: {
                            Text("Clear conversion history").foregroundStyle(Color.danger)
                                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(app.history.records.isEmpty)
                        .opacity(app.history.records.isEmpty ? 0.5 : 1)
                    }
                    .rows()
                }
                link("About AUDORA", "Version \(AppConfiguration.version)") { AboutView() }.rows()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .screen()
        .navigationTitle("Settings")
        .confirmationDialog("Clear conversion history?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) { app.history.clear() }
        } message: { Text("Your converted files are kept.") }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title)
            content()
        }
    }

    private func link<Target: View>(_ title: String, _ value: String, @ViewBuilder _ target: @escaping () -> Target) -> some View {
        NavigationLink(destination: target) { InfoRow(title: title, value: value, showsChevron: true) }.buttonStyle(.plain)
    }
}

private extension View {
    func rows() -> some View {
        padding(.horizontal, 16).background(Color.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct PrivacyView: View {
    private let points = [
        ("iphone", "Converted on your iPhone", "Videos and audio are never uploaded. AUDORA works without internet."),
        ("person.crop.circle.badge.xmark", "No account", "There is nothing to sign in to."),
        ("eye.slash", "No tracking", "There are no ads and no analytics."),
        ("photo", "Only what you choose", "AUDORA sees the videos you pick, not your whole photo library."),
        ("folder", "Files you can see", "Results are in the Files app under On My iPhone, AUDORA. Temporary copies are deleted after use."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(points, id: \.1) { icon, title, text in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: icon).font(.title3).foregroundStyle(Color.brandText).frame(width: 30).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title).font(.headline)
                            Text(text).font(.subheadline).foregroundStyle(Color.muted)
                        }
                    }
                }
            }
            .card(padding: 20)
            .padding(20)
        }
        .screen()
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    WaveBars(peaks: WaveBars.brand).frame(height: 64)
                    Text(AppConfiguration.name).font(.title.weight(.heavy)).tracking(2)
                    Text("\(AppConfiguration.tagline)\nVersion \(AppConfiguration.version)").font(.subheadline).foregroundStyle(Color.muted)
                    Link("Source code on GitHub", destination: AppConfiguration.sourceCode).frame(minHeight: 44)
                }
                .card(padding: 20)
                VStack(alignment: .leading, spacing: 10) {
                    Text("MP3 encoder").font(.headline)
                    Text("AUDORA uses LAME \(MP3Encoder.version), an open-source MP3 encoder under the GNU LGPL. It is included unmodified as a separate framework, with its source code in the AUDORA repository.")
                        .font(.subheadline).foregroundStyle(Color.muted)
                    Link("LAME website", destination: AppConfiguration.lameSite).frame(minHeight: 44)
                    NavigationLink("Read the license") { LicenseView() }.frame(minHeight: 44)
                }
                .card(padding: 20)
            }
            .padding(20)
        }
        .screen()
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LicenseView: View {
    private let paragraphs: [String] = {
        guard let url = Bundle.main.url(forResource: "COPYING", withExtension: nil),
              let data = try? Data(contentsOf: url) else { return ["The license is in the AUDORA repository, in Vendor/LAME/license."] }
        return String(decoding: data, as: UTF8.self).components(separatedBy: "\n\n")
    }()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { Text($0.element).font(.footnote) }
            }
            .padding(20)
        }
        .screen()
        .navigationTitle("GNU LGPL")
        .navigationBarTitleDisplayMode(.inline)
    }
}
