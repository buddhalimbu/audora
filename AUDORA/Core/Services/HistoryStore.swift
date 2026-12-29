import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class HistoryStore {
    private(set) var records: [ConversionRecord] = []
    @ObservationIgnored private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init(inMemory: Bool = false) {
        // On the first launch this folder doesn’t exist yet.
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        let schema = Schema([ConversionRecord.self])
        if let stored = try? ModelContainer(
            for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)) {
            container = stored
        } else {
            // History is a convenience: conversions must work even if it can’t be opened.
            container = try! ModelContainer(
                for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        }
        reload()
        // Anything still “converting” was stopped when the app closed.
        for record in records where record.status == .processing {
            record.status = .interrupted
            record.message = AudoraError.interrupted.errorDescription
        }
        save()
    }

    func begin(_ job: ConversionJob) {
        if let old = records.first(where: { $0.id == job.id }) {
            old.status = .processing
            old.message = nil
            old.date = .now
        } else {
            context.insert(ConversionRecord(
                id: job.id, originalName: job.originalName,
                outputName: "\(job.outputName).\(job.settings.format.ext)",
                inputFormat: job.inputFormat, outputFormat: job.settings.format.name))
        }
        save()
    }

    func finish(_ id: UUID, status: ConversionStatus, outputName: String? = nil, message: String? = nil) {
        guard let record = records.first(where: { $0.id == id }) else { return }
        record.status = status
        record.message = message
        if let outputName { record.outputName = outputName }
        save()
    }

    func renamed(from old: String, to new: String) {
        for record in records where record.outputName == old && record.status == .completed { record.outputName = new }
        save()
    }

    func delete(_ record: ConversionRecord) {
        context.delete(record)
        save()
    }

    func clear() {
        for record in records where record.status != .processing { context.delete(record) }
        save()
    }

    private func save() {
        try? context.save()
        reload()
    }

    private func reload() {
        records = (try? context.fetch(FetchDescriptor<ConversionRecord>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
    }
}
