import AVFoundation
import Foundation

/// Every problem the app can show to the user, with plain wording.
enum AudoraError: LocalizedError, Equatable {
    case unsupportedMedia
    case invalidMedia
    case noAudioTrack
    case protectedMedia
    case encoderUnavailable(String)
    case exportFailed(String)
    case verificationFailed(String)
    case insufficientStorage(needed: Int64)
    case fileTooLarge(String)
    case fileAccess
    case photoUnavailable
    case fileMissing
    case nameInUse
    case interrupted
    case cancelled

    var title: String {
        switch self {
        case .unsupportedMedia: return "Format not supported"
        case .invalidMedia: return "File can’t be read"
        case .noAudioTrack: return "No sound found"
        case .protectedMedia: return "Protected file"
        case .encoderUnavailable: return "Encoder not available"
        case .exportFailed, .verificationFailed: return "Conversion failed"
        case .insufficientStorage: return "Not enough storage"
        case .fileTooLarge: return "Result too large"
        case .fileAccess, .fileMissing: return "Can’t open the file"
        case .photoUnavailable: return "Can’t load from Photos"
        case .nameInUse: return "Name already used"
        case .interrupted: return "Conversion interrupted"
        case .cancelled: return "Cancelled"
        }
    }

    var errorDescription: String? {
        switch self {
        case .unsupportedMedia:
            return "iOS can’t open this type of file. MP4, MOV, M4V, MP3, M4A, WAV, AIFF and CAF work."
        case .invalidMedia:
            return "The file is damaged or incomplete, so its sound can’t be read."
        case .noAudioTrack:
            return "This file has no sound to convert."
        case .protectedMedia:
            return "This file is copy-protected and can’t be converted."
        case .encoderUnavailable(let format):
            return "\(format) can’t be created with these settings. Try another bitrate or sample rate."
        case .exportFailed(let reason):
            return "The file couldn’t be created. \(reason)"
        case .verificationFailed(let format):
            return "The result wasn’t a valid \(format) file, so it was removed. Try again."
        case .insufficientStorage(let needed):
            return "Free up about \(Format.size(needed)) on your iPhone, then try again."
        case .fileTooLarge(let format):
            return "\(format) files can’t be larger than 4 GB. Choose a compressed format such as MP3."
        case .fileAccess:
            return "AUDORA couldn’t get access to this file. Choose it again from Files."
        case .photoUnavailable:
            return "The video couldn’t be loaded. If it’s stored in iCloud, connect to the internet and try again."
        case .fileMissing:
            return "This file is no longer on your iPhone."
        case .nameInUse:
            return "Another file already has this name. Choose a different one."
        case .interrupted:
            return "iOS stopped the conversion while the app was in the background. Tap Retry to start it again."
        case .cancelled:
            return "You cancelled this conversion."
        }
    }

    /// Turns any system error into one of ours.
    static func wrap(_ error: Error) -> AudoraError {
        if let known = error as? AudoraError { return known }
        if error is CancellationError { return .cancelled }
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain {
            switch ns.code {
            case NSFileWriteOutOfSpaceError: return .insufficientStorage(needed: 200_000_000)
            case NSFileReadNoPermissionError, NSFileWriteNoPermissionError: return .fileAccess
            case NSFileNoSuchFileError, NSFileReadNoSuchFileError: return .fileMissing
            case NSUserCancelledError: return .cancelled
            default: break
            }
        }
        if ns.domain == NSPOSIXErrorDomain, ns.code == Int(ENOSPC) {
            return .insufficientStorage(needed: 200_000_000)
        }
        if ns.domain == AVFoundationErrorDomain {
            switch AVError.Code(rawValue: ns.code) {
            case .operationInterrupted, .mediaServicesWereReset, .sessionWasInterrupted: return .interrupted
            case .diskFull: return .insufficientStorage(needed: 200_000_000)
            case .contentIsProtected: return .protectedMedia
            case .fileFormatNotRecognized, .decoderNotFound: return .unsupportedMedia
            case .fileFailedToParse, .decodeFailed, .contentIsNotAuthorized: return .invalidMedia
            default: break
            }
        }
        return .exportFailed(ns.localizedDescription)
    }
}
