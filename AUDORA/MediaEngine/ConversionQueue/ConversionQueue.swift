import Observation
import UIKit

@MainActor
@Observable
final class ConversionJob: Identifiable {
    enum State: Equatable {
        case waiting, running, completed(URL), cancelled
        case failed(AudoraError)

        var isFinished: Bool { self != .waiting && self != .running }
    }

    let id = UUID()
    let originalName: String
    let inputFormat: String
    let settings: ConversionSettings
    let outputName: String
    let range: ClosedRange<Double>?
    /// Released after success, which deletes the private copy of the source.
    fileprivate(set) var item: MediaItem?
    fileprivate(set) var state: State = .waiting
    fileprivate(set) var progress = 0.0

    init(item: MediaItem, settings: ConversionSettings, outputName: String, range: ClosedRange<Double>? = nil) {
        self.item = item
        self.originalName = item.originalName
        self.inputFormat = item.inputFormat
        self.settings = settings
        self.outputName = FileNaming.sanitize(outputName)
        self.range = range
    }

    var canRetry: Bool {
        guard item != nil else { return false }
        if case .failed = state { return true }
        return state == .cancelled
    }
}

/// Runs conversions one after another, so large files never compete for memory.
@MainActor
@Observable
final class ConversionQueue {
    private(set) var jobs: [ConversionJob] = []
    @ObservationIgnored private var task: Task<URL, Error>?
    @ObservationIgnored private var running: ConversionJob?
    @ObservationIgnored private var background: UIBackgroundTaskIdentifier = .invalid
    private let history: HistoryStore
    private let library: LibraryStore

    init(history: HistoryStore, library: LibraryStore) {
        self.history = history
        self.library = library
    }

    var active: [ConversionJob] { jobs.filter { !$0.state.isFinished } }
    var finished: [ConversionJob] { jobs.filter { $0.state.isFinished } }

    func add(_ new: [ConversionJob]) {
        jobs.append(contentsOf: new)
        startNext()
    }

    func cancel(_ job: ConversionJob) {
        if job === running {
            task?.cancel()
        } else if job.state == .waiting {
            job.state = .cancelled
            history.begin(job)
            history.finish(job.id, status: .cancelled)
        }
    }

    func retry(_ job: ConversionJob) {
        guard job.canRetry else { return }
        job.progress = 0
        job.state = .waiting
        jobs.removeAll { $0 === job }
        jobs.append(job)
        startNext()
    }

    func remove(_ job: ConversionJob) {
        guard job.state.isFinished else { return }
        jobs.removeAll { $0 === job }
    }

    func clearCompleted() { jobs.removeAll { if case .completed = $0.state { return true } else { return false } } }

    private func startNext() {
        guard running == nil else { return }
        guard let job = jobs.first(where: { $0.state == .waiting }), let item = job.item else {
            UIApplication.shared.isIdleTimerDisabled = false
            endBackground()
            return
        }
        running = job
        job.state = .running
        history.begin(job)
        UIApplication.shared.isIdleTimerDisabled = true
        beginBackground()
        let settings = job.settings
        let range = job.range
        let work = Task.detached(priority: .userInitiated) {
            try await ConversionEngine.convert(item, settings: settings, range: range) { value in
                Task { @MainActor in if job.state == .running { job.progress = max(job.progress, value) } }
            }
        }
        task = work
        Task {
            do {
                let temporary = try await work.value
                let saved = try library.adopt(temporary, name: job.outputName, ext: settings.format.ext)
                job.progress = 1
                job.state = .completed(saved)
                job.item = nil
                history.finish(job.id, status: .completed, outputName: saved.lastPathComponent)
            } catch {
                let problem = AudoraError.wrap(error)
                job.state = problem == .cancelled ? .cancelled : .failed(problem)
                let status: ConversionStatus = problem == .cancelled ? .cancelled
                    : problem == .interrupted ? .interrupted : .failed
                history.finish(job.id, status: status, message: problem.errorDescription)
            }
            running = nil
            task = nil
            startNext()
        }
    }

    // iOS gives a short extra time after the user leaves the app.
    private func beginBackground() {
        guard background == .invalid else { return }
        background = UIApplication.shared.beginBackgroundTask(withName: "Conversion") { [weak self] in
            MainActor.assumeIsolated { self?.endBackground() }
        }
    }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }
}
