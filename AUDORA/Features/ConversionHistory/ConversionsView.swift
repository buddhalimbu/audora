import SwiftUI

struct ConversionsView: View {
    @Environment(AppModel.self) private var app
    @State private var section = Section.queue

    enum Section: Hashable { case queue, history }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PillPicker(options: [(Section.queue, "Queue"), (.history, "History")], selection: $section)
                if section == .queue { queue } else { history }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .screen()
        .navigationTitle("Conversions")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { app.show(.batch) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add files")
            }
        }
    }

    // MARK: Queue

    @ViewBuilder private var queue: some View {
        if app.queue.jobs.isEmpty {
            EmptyState(icon: "arrow.left.arrow.right", title: "Nothing converting",
                       message: "Files you convert appear here with their progress.")
        }
        if !app.queue.active.isEmpty {
            group("In progress") { ForEach(app.queue.active) { JobRow(job: $0) } }
        }
        if !app.queue.finished.isEmpty {
            group("Finished", action: hasCompleted ? ("Clear done", { app.queue.clearCompleted() }) : nil) {
                ForEach(app.queue.finished) { JobRow(job: $0) }
            }
        }
    }

    private var hasCompleted: Bool {
        app.queue.finished.contains { if case .completed = $0.state { return true } else { return false } }
    }

    private func group<Content: View>(_ title: String, action: (String, () -> Void)? = nil,
                                      @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if let action {
                    Button(action.0) { withAnimation { action.1() } }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
            }
            content()
        }
    }

    // MARK: History

    @ViewBuilder private var history: some View {
        if app.history.records.isEmpty {
            EmptyState(icon: "clock", title: "No history yet", message: "A record of every conversion is kept here, only on this iPhone.")
        } else {
            VStack(spacing: 10) { ForEach(app.history.records) { HistoryRow(record: $0) } }
        }
    }
}

private struct JobRow: View {
    let job: ConversionJob
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                FormatBadge(text: job.settings.format.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.originalName).font(.callout.weight(.semibold)).lineLimit(1)
                    Text(status).font(.footnote).monospacedDigit().foregroundStyle(isFailed ? Color.danger : Color.muted)
                }
                Spacer(minLength: 4)
                actions
            }
            if job.state == .running {
                ProgressView(value: job.progress).tint(Color.brand).padding(.trailing, 6)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 12)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
    }

    private var isFailed: Bool { if case .failed = job.state { return true } else { return false } }

    private var status: String {
        switch job.state {
        case .waiting: return "Waiting"
        case .running: return "Converting, \(job.progress.formatted(.percent.precision(.fractionLength(0))))"
        case .completed(let url): return "Done, \(Format.size(Storage.size(of: url)))"
        case .cancelled: return "Cancelled"
        case .failed(let problem): return problem.errorDescription ?? problem.title
        }
    }

    @ViewBuilder private var actions: some View {
        switch job.state {
        case .waiting, .running:
            icon("xmark", "Cancel \(job.originalName)", .muted) { app.queue.cancel(job) }
        case .completed(let url):
            icon("play.fill", "Play \(job.originalName)", .brandText) { app.play(url) }
        case .failed, .cancelled:
            Button("Retry") { app.queue.retry(job) }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            icon("xmark", "Remove \(job.originalName)", .muted) { app.queue.remove(job) }
        }
    }

    private func icon(_ name: String, _ label: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).foregroundStyle(color).frame(width: 44, height: 44) }
            .accessibilityLabel(label)
    }
}

private struct HistoryRow: View {
    let record: ConversionRecord
    @Environment(AppModel.self) private var app
    @State private var confirmsDelete = false

    private var file: LibraryFile? { record.status == .completed ? app.library.file(named: record.outputName) : nil }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            FormatBadge(text: record.outputFormat)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.outputName).font(.callout.weight(.semibold)).lineLimit(2)
                Text("From \(record.originalName)").font(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                Text("\(record.inputFormat) to \(record.outputFormat), \(record.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote).foregroundStyle(Color.muted)
                Text(status).font(.footnote.weight(.semibold))
                    .foregroundStyle(record.status == .failed || record.status == .interrupted ? Color.danger : Color.onLavender)
            }
            Spacer(minLength: 4)
            Menu {
                if let file {
                    Button { app.play(file.url) } label: { Label("Play", systemImage: "play") }
                    ShareLink(item: file.url)
                    Button { app.reuse(file, trim: false) } label: { Label("Convert again", systemImage: "arrow.left.arrow.right") }
                }
                Button { app.history.delete(record) } label: { Label("Remove from history", systemImage: "clock.badge.xmark") }
                if file != nil {
                    Button(role: .destructive) { confirmsDelete = true } label: { Label("Delete file", systemImage: "trash") }
                }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Color.muted).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("More for \(record.outputName)")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 12)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
        .confirmationDialog("Delete this file?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Delete file", role: .destructive) {
                if let file { app.delete([file]) }
                app.history.delete(record)
            }
        } message: { Text("The converted file is removed from this iPhone. Your original is not touched.") }
    }

    private var status: String {
        if record.status == .completed { return file == nil ? "Done, file moved or deleted" : "Done" }
        return record.message ?? record.status.name
    }
}
