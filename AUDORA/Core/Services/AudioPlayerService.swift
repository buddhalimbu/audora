import AVFoundation
import MediaPlayer
import Observation

/// Plays library files, with a queue, background sound and lock-screen controls.
@MainActor
@Observable
final class AudioPlayerService: NSObject {
    private(set) var queue: [LibraryFile] = []
    private(set) var index = 0
    private(set) var isPlaying = false
    private(set) var time = 0.0
    private(set) var duration = 0.0
    var problem: AudoraError?

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var resumeAfterInterruption = false

    var current: LibraryFile? { queue.indices.contains(index) ? queue[index] : nil }
    var hasNext: Bool { index + 1 < queue.count }
    var upNext: [LibraryFile] { hasNext ? Array(queue[(index + 1)...]) : [] }

    override init() {
        super.init()
        setUpRemoteCommands()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(interrupted), name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
    }

    /// Plays `file` and queues the files that follow it in `list`.
    func play(_ file: LibraryFile, in list: [LibraryFile]) {
        queue = list.contains(file) ? list : [file]
        index = queue.firstIndex(of: file) ?? 0
        load(andPlay: true)
    }

    func toggle() { isPlaying ? pause() : resume() }

    func resume() {
        guard let player else { return }
        do { try activate() } catch { problem = .fileAccess; return }
        isPlaying = player.play()
        startTicker()
        updateNowPlaying()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        stopTicker()
        updateNowPlaying()
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        player.currentTime = min(max(0, seconds), max(0, player.duration - 0.05))
        time = player.currentTime
        updateNowPlaying()
    }

    func next() {
        guard hasNext else { return }
        index += 1
        load(andPlay: true)
    }

    func previous() {
        if time > 3 || index == 0 { seek(to: 0) } else {
            index -= 1
            load(andPlay: true)
        }
    }

    func jump(to file: LibraryFile) {
        guard let target = queue.firstIndex(of: file) else { return }
        index = target
        load(andPlay: true)
    }

    func stop() {
        player?.stop()
        player = nil
        queue = []
        index = 0
        isPlaying = false
        time = 0
        duration = 0
        stopTicker()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func filesDeleted(_ urls: Set<URL>) {
        guard let current else { return }
        if urls.contains(current.url) { stop(); return }
        queue.removeAll { urls.contains($0.url) }
        index = queue.firstIndex(of: current) ?? 0
    }

    func fileRenamed(from old: URL, to file: LibraryFile?) {
        guard let file, let position = queue.firstIndex(where: { $0.url == old }) else { return }
        queue[position] = file
        updateNowPlaying()
    }

    private func load(andPlay: Bool) {
        stopTicker()
        guard let file = current else { return }
        do {
            guard FileManager.default.fileExists(atPath: file.url.path) else { throw AudoraError.fileMissing }
            let new = try AVAudioPlayer(contentsOf: file.url)
            new.delegate = self
            new.prepareToPlay()
            player = new
            duration = new.duration
            time = 0
            if andPlay { resume() }
        } catch {
            stop()
            let known = AudoraError.wrap(error)
            if case .exportFailed = known { problem = .invalidMedia } else { problem = known }
        }
    }

    private func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
    }

    private func startTicker() {
        stopTicker()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let player = self.player else { return }
                self.time = player.currentTime
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    // MARK: Lock screen

    private func updateNowPlaying() {
        guard let file = current, let player else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: file.name,
            MPMediaItemPropertyArtist: "AUDORA",
            MPMediaItemPropertyPlaybackDuration: player.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: player.currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        let commands = MPRemoteCommandCenter.shared()
        commands.nextTrackCommand.isEnabled = hasNext
        commands.previousTrackCommand.isEnabled = true
    }

    private func setUpRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor (AudioPlayerService) -> Void) {
            command.addTarget { [weak self] _ in
                Task { @MainActor in if let self, self.current != nil { action(self) } }
                return .success
            }
        }
        on(commands.playCommand) { $0.resume() }
        on(commands.pauseCommand) { $0.pause() }
        on(commands.togglePlayPauseCommand) { $0.toggle() }
        on(commands.nextTrackCommand) { $0.next() }
        on(commands.previousTrackCommand) { $0.previous() }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }

    // MARK: Calls and headphones

    @objc nonisolated private func interrupted(_ note: Notification) {
        let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
            .flatMap(AVAudioSession.InterruptionType.init(rawValue:))
        let options = AVAudioSession.InterruptionOptions(
            rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
        Task { @MainActor in
            if type == .began {
                resumeAfterInterruption = isPlaying
                if isPlaying { pause() }
            } else if type == .ended {
                if resumeAfterInterruption, options.contains(.shouldResume) { resume() }
                resumeAfterInterruption = false
            }
        }
    }

    @objc nonisolated private func routeChanged(_ note: Notification) {
        let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
            .flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
        // Unplugging headphones should not start playing out loud.
        if reason == .oldDeviceUnavailable { Task { @MainActor in if isPlaying { pause() } } }
    }
}

extension AudioPlayerService: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if hasNext { next() } else {
                pause()
                seek(to: 0)
            }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            stop()
            problem = .invalidMedia
        }
    }
}
