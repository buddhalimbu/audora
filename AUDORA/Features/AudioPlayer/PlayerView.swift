import MediaPlayer
import SwiftUI

struct PlayerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var peaks: [Float] = []
    @State private var scrub: Double?
    @State private var showsQueue = false

    private var player: AudioPlayerService { app.player }

    var body: some View {
        NavigationStack {
            Group { if let file = player.current { content(file) } else { Color.clear } }
                .screen()
                .navigationTitle("Now playing")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Image(systemName: "chevron.down") }.accessibilityLabel("Close player")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        if let file = player.current { ShareLink(item: file.url) }
                    }
                }
        }
        .onChange(of: player.current == nil) { _, gone in if gone { dismiss() } }
        .sheet(isPresented: $showsQueue) { QueueView().presentationDetents([.medium, .large]) }
        .task(id: player.current?.url) { await loadPeaks() }
    }

    private func content(_ file: LibraryFile) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                WaveBars(peaks: artwork, on: Color(red: 0.72, green: 0.61, blue: 0.98))
                    .padding(28)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 300)
                    .background(Color(red: 0.23, green: 0.18, blue: 0.41), in: RoundedRectangle(cornerRadius: 36))
                VStack(alignment: .leading, spacing: 3) {
                    Text(file.name).font(.title2.weight(.bold)).lineLimit(2)
                    Text("\(file.badge), \(Format.size(file.size))").font(.subheadline).foregroundStyle(Color.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                scrubber
                controls
                SystemVolume().frame(height: 34)
                Button { showsQueue = true } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Up next").font(.footnote).foregroundStyle(Color.muted)
                            Text(player.upNext.first?.name ?? "End of the list").font(.callout.weight(.semibold)).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "list.bullet")
                    }
                    .card()
                }
                .buttonStyle(.plain)
            }
            .padding(24)
        }
    }

    private var scrubber: some View {
        let shown = scrub ?? player.time
        let duration = max(player.duration, 0.01)
        return VStack(spacing: 8) {
            GeometryReader { geometry in
                WaveBars(peaks: peaks.isEmpty ? [Float](repeating: 0.06, count: 48) : peaks,
                         isOn: { Double($0) / Double(max(peaks.count, 48)) < shown / duration })
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { scrub = min(max(0, $0.location.x / geometry.size.width), 1) * duration }
                        .onEnded { _ in
                            if let scrub { player.seek(to: scrub) }
                            scrub = nil
                        })
            }
            .frame(height: 72)
            .accessibilityElement()
            .accessibilityLabel("Position")
            .accessibilityValue("\(Format.clock(shown)) of \(Format.clock(duration))")
            .accessibilityAdjustableAction { player.seek(to: player.time + ($0 == .increment ? 10 : -10)) }
            HStack {
                Text(Format.clock(shown))
                Spacer()
                Text(Format.clock(player.duration))
            }
            .font(.footnote).monospacedDigit().foregroundStyle(Color.muted)
        }
    }

    private var controls: some View {
        HStack(spacing: 30) {
            Button { player.previous() } label: { Image(systemName: "backward.end.fill").font(.title2).frame(width: 56, height: 56) }
                .accessibilityLabel("Previous")
            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.largeTitle).foregroundStyle(.white)
                    .frame(width: 80, height: 80).background(Color.brand, in: Circle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Button { player.next() } label: { Image(systemName: "forward.end.fill").font(.title2).frame(width: 56, height: 56) }
                .disabled(!player.hasNext)
                .opacity(player.hasNext ? 1 : 0.35)
                .accessibilityLabel("Next")
        }
        .buttonStyle(.plain)
    }

    private var artwork: [Float] {
        guard peaks.count >= 16 else { return Array(WaveBars.brand.prefix(16)) }
        let group = peaks.count / 16
        return (0..<16).map { peaks[($0 * group)..<(($0 + 1) * group)].max() ?? 0 }
    }

    private func loadPeaks() async {
        peaks = []
        guard let file = player.current,
              let item = try? await MediaInspector.inspect(file.url, originalName: file.fileName, lease: nil),
              let loaded = try? await WaveformGenerator.peaks(for: item, bars: 48) else { return }
        withAnimation { peaks = loaded }
    }
}

private struct QueueView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(app.player.queue) { file in
                Button { app.player.jump(to: file) } label: {
                    HStack(spacing: 12) {
                        FormatBadge(text: file.badge)
                        Text(file.name).foregroundStyle(Color.ink).lineLimit(1)
                        Spacer()
                        if file == app.player.current {
                            Image(systemName: "speaker.wave.2.fill").foregroundStyle(Color.brandText).accessibilityLabel("Playing")
                        }
                    }
                }
                .listRowBackground(Color.card)
            }
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// Apple’s own volume slider, which changes the real iPhone volume.
private struct SystemVolume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView()
        view.tintColor = UIColor(Color.brand)
        return view
    }

    func updateUIView(_ view: MPVolumeView, context: Context) {}
}

/// Small bar shown above the tabs while something is loaded.
private struct MiniPlayer: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let file = app.player.current {
            HStack(spacing: 12) {
                Button { app.showsPlayer = true } label: {
                    HStack(spacing: 12) {
                        FormatBadge(text: file.badge)
                        Text(file.name).font(.callout.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Open player, \(file.name)")
                Button { app.player.toggle() } label: {
                    Image(systemName: app.player.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel(app.player.isPlaying ? "Pause" : "Play")
                Button { app.player.stop() } label: { Image(systemName: "xmark").foregroundStyle(Color.muted).frame(width: 40, height: 44) }
                    .accessibilityLabel("Stop and close")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.ink)
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .padding(.vertical, 8)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}

extension View {
    func miniPlayer() -> some View { safeAreaInset(edge: .bottom, spacing: 0) { MiniPlayer() } }
}
