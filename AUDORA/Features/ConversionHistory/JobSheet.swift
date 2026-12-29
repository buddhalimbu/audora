import SwiftUI

/// Follows one conversion from start to finish.
struct JobSheet: View {
    let job: ConversionJob
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var exporting: LibraryFile?

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            WaveBars(peaks: WaveBars.brand, isOn: { Double($0) < job.progress * Double(WaveBars.brand.count) })
                .frame(height: 96)
                .animation(.easeOut, value: job.progress)
            content
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screen()
        .presentationDetents([.fraction(0.65), .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: job.state) { _, new in if case .completed = new { return true } else { return false } }
        .saveToFiles($exporting)
    }

    @ViewBuilder private var content: some View {
        switch job.state {
        case .waiting:
            heading("Waiting", "\(job.originalName) starts when the files before it are done.")
            secondary("Cancel conversion") { app.queue.cancel(job) }
        case .running:
            heading(job.progress.formatted(.percent.precision(.fractionLength(0))),
                    "Converting \(job.originalName) to \(job.settings.format.name). Keep AUDORA open for the fastest result.")
            secondary("Cancel conversion") { app.queue.cancel(job) }
        case .completed(let url):
            if let file = app.library.files.first(where: { $0.url == url }) { done(file) } else {
                heading("File removed", "This file is no longer in your library.")
                secondary("Close") { dismiss() }
            }
        case .failed(let problem):
            heading(problem.title, problem.errorDescription ?? "")
            Button("Retry") { app.queue.retry(job) }.buttonStyle(PrimaryButtonStyle())
            secondary("Close") { dismiss() }
        case .cancelled:
            heading("Cancelled", "Nothing was saved.")
            Button("Start again") { app.queue.retry(job) }.buttonStyle(PrimaryButtonStyle())
            secondary("Close") { dismiss() }
        }
    }

    @ViewBuilder private func done(_ file: LibraryFile) -> some View {
        heading("Your \(job.settings.format.name) is ready", "\(file.fileName)\n\(Format.size(file.size))")
        Button {
            dismiss()
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                app.play(file.url, in: [file])
            }
        } label: { Label("Play", systemImage: "play.fill") }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("playResult")
        HStack(spacing: 10) {
            ShareLink(item: file.url) { Label("Share", systemImage: "square.and.arrow.up").quietButton() }
            Button { exporting = file } label: { Label("Save to Files", systemImage: "folder").quietButton() }
        }
        secondary("Done") { dismiss() }
    }

    private func heading(_ title: String, _ message: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.title.weight(.bold)).monospacedDigit().contentTransition(.numericText())
            Text(message).font(.subheadline).foregroundStyle(Color.muted)
        }
        .multilineTextAlignment(.center)
    }

    private func secondary(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
    }
}

extension View {
    func quietButton() -> some View {
        font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.onLavender)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.lavender, in: Capsule())
    }
}
