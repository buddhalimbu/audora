import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(AppConfiguration.name).font(.largeTitle.weight(.heavy)).tracking(2)
                        .accessibilityAddTraits(.isHeader)
                    Text(AppConfiguration.tagline).font(.subheadline).foregroundStyle(Color.muted)
                }
                hero
                tools
                recent
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .screen()
        .miniPlayer()
        .toolbar(.hidden, for: .navigationBar)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(LinearGradient(colors: [Color(red: 0.6, green: 0.44, blue: 0.96), .brand],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 104)
                    .overlay { Image(systemName: "play.fill").font(.title2).foregroundStyle(.white) }
                WaveBars(peaks: WaveBars.brand, isOn: { $0 > 8 },
                         on: Color(red: 0.85, green: 0.8, blue: 0.98), off: Color(red: 0.66, green: 0.55, blue: 0.96))
            }
            .frame(height: 76)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Convert Your Video").font(.title2.weight(.bold)).foregroundStyle(.white)
                Text("Turn any video into a real MP3, right on your iPhone.")
                    .font(.subheadline).foregroundStyle(Color(red: 0.81, green: 0.78, blue: 0.89))
            }
            ImportButtons { items in
                if let item = items.first { app.show(item.hasVideo ? .video(item) : .audio(item)) }
            }
        }
        .padding(20)
        .background(Color.hero, in: RoundedRectangle(cornerRadius: 28))
    }

    private var tools: some View {
        HStack(alignment: .top, spacing: 10) {
            tool("Audio Converter", "arrow.left.arrow.right", .audio(nil))
            tool("Audio Trimmer", "scissors", .trimmer(nil))
            tool("Batch Convert", "square.stack", .batch)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tool(_ title: String, _ icon: String, _ route: Route) -> some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon).font(.title3.weight(.semibold)).foregroundStyle(Color.brandText).frame(height: 26)
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if !app.library.files.isEmpty {
                    Button(app.library.files.count == 1 ? "1 converted file" : "\(app.library.files.count) converted files") {
                        app.tab = .files
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                }
            }
            if app.library.files.isEmpty {
                EmptyState(icon: "waveform", title: "No conversions yet",
                           message: "Choose a video above and your first MP3 will appear here.")
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
            } else {
                let files = Array(app.library.files.prefix(4))
                VStack(spacing: 0) {
                    ForEach(files) { file in
                        FileRow(file: file) { app.play(file.url) }
                        if file != files.last { Hairline() }
                    }
                }
                .card(padding: 0)
            }
        }
    }
}
