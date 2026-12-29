import Foundation
import SwiftData

enum ConversionStatus: String, Codable, Sendable {
    case processing, completed, failed, cancelled, interrupted

    var name: String {
        switch self {
        case .processing: return "Converting"
        case .completed: return "Done"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        case .interrupted: return "Interrupted"
        }
    }
}

/// One line of conversion history, kept only on this iPhone.
@Model
final class ConversionRecord {
    @Attribute(.unique) var id: UUID
    var originalName: String
    var outputName: String
    var inputFormat: String
    var outputFormat: String
    var date: Date
    var statusRaw: String
    var message: String?

    var status: ConversionStatus {
        get { ConversionStatus(rawValue: statusRaw) ?? .failed }
        set { statusRaw = newValue.rawValue }
    }

    init(id: UUID, originalName: String, outputName: String, inputFormat: String, outputFormat: String) {
        self.id = id
        self.originalName = originalName
        self.outputName = outputName
        self.inputFormat = inputFormat
        self.outputFormat = outputFormat
        self.date = .now
        self.statusRaw = ConversionStatus.processing.rawValue
    }
}
