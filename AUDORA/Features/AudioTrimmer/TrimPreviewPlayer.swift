import AVFoundation
import Observation

/// Plays only the selected part of a file.
@MainActor
@Observable
final class TrimPreviewPlayer {
    private(set) var isPlaying = false
    private(set) var time: Double
    @ObservationIgnored private let player: AVPlayer
    @ObservationIgnored private var observer: Any?
    @ObservationIgnored private var end = 0.0

    init(url: URL, start: Double) {
        player = AVPlayer(playerItem: AVPlayerItem(asset: MediaInspector.asset(url)))
        time = start
        observer = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] now in
            MainActor.assumeIsolated { self?.tick(now.seconds) }
        }
    }

    func play(_ range: ClosedRange<Double>) {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        end = range.upperBound
        if time < range.lowerBound || time >= range.upperBound - 0.05 { seek(to: range.lowerBound) }
        isPlaying = true
        player.play()
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func seek(to seconds: Double) {
        time = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 48_000), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func close() {
        pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
        player.replaceCurrentItem(with: nil)
    }

    private func tick(_ now: Double) {
        guard isPlaying, now.isFinite else { return }
        time = now
        if now >= end || (player.currentItem?.status == .failed) {
            pause()
            time = min(now, end)
        }
    }
}
