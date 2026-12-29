import SwiftUI

/// Waveform, handles, times and transport. Shared by the trimmer tool and the video converter.
struct TrimControls: View {
    let item: MediaItem
    @Binding var start: Double
    @Binding var end: Double

    @Environment(AppModel.self) private var app
    @State private var player: TrimPreviewPlayer?
    @State private var peaks: [Float] = []
    @State private var problem: AudoraError?
    @State private var editing: Edge?
    @State private var typed = ""

    enum Edge { case start, end }
    private var minimum: Double { min(0.1, item.duration) }
    private var time: Double { player?.time ?? start }

    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 2) {
                Text(item.baseName).font(.headline).lineLimit(1)
                Text(Format.precise(time)).font(.system(size: 54, weight: .bold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text("of \(Format.precise(item.duration))").font(.subheadline).foregroundStyle(Color.muted)
            }
            VStack(spacing: 10) {
                waveform
                HStack {
                    ForEach(0..<5) { i in
                        Text(Format.clock(item.duration * Double(i) / 4))
                        if i < 4 { Spacer() }
                    }
                }
                .font(.footnote).monospacedDigit().foregroundStyle(Color.muted)
            }
            HStack(spacing: 10) {
                timeCard("Start", start, .start)
                timeCard("End", end, .end)
            }
            Text("Selected \(Format.precise(end - start))").font(.subheadline).monospacedDigit().foregroundStyle(Color.muted)
            HStack(spacing: 28) {
                transport("backward.end.fill", "Go to start of selection") { player?.seek(to: start) }
                Button { toggle() } label: {
                    Image(systemName: player?.isPlaying == true ? "pause.fill" : "play.fill")
                        .font(.title).frame(width: 72, height: 72).background(Color.card, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(player?.isPlaying == true ? "Pause" : "Play selection")
                transport("arrow.uturn.backward", "Select everything") {
                    player?.pause()
                    start = 0
                    end = item.duration
                    player?.seek(to: 0)
                }
            }
        }
        .task {
            player = TrimPreviewPlayer(url: item.url, start: start)
            app.player.pause()
            do { peaks = try await WaveformGenerator.peaks(for: item, bars: 70) } catch {
                let known = AudoraError.wrap(error)
                if known != .cancelled { problem = known }
            }
        }
        .onDisappear {
            player?.close()
            player = nil
        }
        .problemAlert($problem)
        .alert(editing == .end ? "End time" : "Start time", isPresented: Binding(
            get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("Minutes:seconds", text: $typed).keyboardType(.numbersAndPunctuation)
            Button("Set") { applyTyped() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("For example 1:27.4") }
    }

    private func transport(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.title3).frame(width: 52, height: 52).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    private func toggle() {
        guard let player else { return }
        player.isPlaying ? player.pause() : player.play(start...end)
    }

    // MARK: Times

    private func set(_ edge: Edge, _ value: Double) {
        player?.pause()
        switch edge {
        case .start:
            start = min(max(0, value), end - minimum)
            player?.seek(to: start)
        case .end:
            end = max(min(item.duration, value), start + minimum)
            player?.seek(to: max(start, end - 2))
        }
    }

    private func applyTyped() {
        if let edge = editing, let value = Format.seconds(from: typed) { set(edge, value) }
        editing = nil
    }

    private func timeCard(_ title: String, _ value: Double, _ edge: Edge) -> some View {
        HStack(spacing: 0) {
            nudge("minus", "\(title) earlier") { set(edge, value - 0.1) }
            Button {
                typed = Format.precise(value)
                editing = edge
            } label: {
                VStack(spacing: 1) {
                    Text(title).font(.caption).foregroundStyle(Color.muted)
                    Text(Format.precise(value)).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title) \(Format.precise(value))")
            .accessibilityHint("Type an exact time")
            nudge("plus", "\(title) later") { set(edge, value + 0.1) }
        }
        .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
    }

    private func nudge(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.subheadline.weight(.bold)).foregroundStyle(Color.brandText)
                .frame(width: 44, height: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    // MARK: Waveform

    private let grip: CGFloat = 22

    private var waveform: some View {
        GeometryReader { geometry in
            // Handles sit outside the selection, so they never cover its edges.
            let width = geometry.size.width - grip * 2
            let x = { (seconds: Double) in grip + width * CGFloat(seconds / max(item.duration, 0.01)) }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 9).fill(Color.lavender)
                    .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.brand, lineWidth: 3) }
                    .frame(width: max(0, x(end) - x(start)) + grip * 2)
                    .offset(x: x(start) - grip)
                Group {
                    if peaks.isEmpty { ProgressView().frame(maxWidth: .infinity) } else {
                        WaveBars(peaks: peaks, isOn: { index in
                            let middle = (Double(index) + 0.5) / Double(peaks.count) * item.duration
                            return middle >= start && middle <= end
                        }).padding(.vertical, 22)
                    }
                }
                .padding(.horizontal, grip)
                .contentShape(Rectangle())
                .onTapGesture { point in
                    let seconds = Double((point.x - grip) / width) * item.duration
                    player?.pause()
                    player?.seek(to: min(max(start, seconds), end))
                }
                handle(.start, "Start handle", start).offset(x: x(start) - grip)
                handle(.end, "End handle", end).offset(x: x(end))
                Capsule().fill(Color.ink).frame(width: 3, height: geometry.size.height + 14)
                    .offset(x: x(min(max(time, 0), item.duration)) - 1.5)
                    .allowsHitTesting(false)
            }
            .coordinateSpace(name: "wave")
            .environment(\.trimScale, TrimScale(secondsPerPoint: item.duration / Double(max(width, 1))))
        }
        .frame(height: 190)
    }

    private func handle(_ edge: Edge, _ label: String, _ value: Double) -> some View {
        TrimHandle(value: value) { set(edge, $0) }
            .frame(width: grip)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(Format.precise(value))
            .accessibilityAdjustableAction { set(edge, value + ($0 == .increment ? 1 : -1)) }
            .accessibilityIdentifier(edge == .start ? "startHandle" : "endHandle")
    }
}

private struct TrimScale: Equatable { var secondsPerPoint = 0.0 }

private struct TrimScaleKey: EnvironmentKey { static let defaultValue = TrimScale() }

private extension EnvironmentValues {
    var trimScale: TrimScale {
        get { self[TrimScaleKey.self] }
        set { self[TrimScaleKey.self] = newValue }
    }
}

private struct TrimHandle: View {
    let value: Double
    let onChange: (Double) -> Void
    @Environment(\.trimScale) private var scale
    @State private var origin: Double?

    var body: some View {
        RoundedRectangle(cornerRadius: 9)
            .fill(Color.brand)
            .overlay { Capsule().fill(.white).frame(width: 3, height: 28) }
            .contentShape(Rectangle().inset(by: -14))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("wave"))
                    .onChanged { drag in
                        let from = origin ?? value
                        origin = from
                        onChange(from + Double(drag.translation.width) * scale.secondsPerPoint)
                    }
                    .onEnded { _ in origin = nil }
            )
            .sensoryFeedback(.selection, trigger: origin == nil)
    }
}
