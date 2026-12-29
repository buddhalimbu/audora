import Observation
import UIKit

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var style: UIUserInterfaceStyle {
        switch self { case .system: return .unspecified; case .light: return .light; case .dark: return .dark }
    }
}

enum NamingRule: String, CaseIterable, Identifiable {
    case original, date, tagged
    var id: String { rawValue }
    var name: String {
        switch self {
        case .original: return "Same as original"
        case .date: return "Original and date"
        case .tagged: return "Original and AUDORA"
        }
    }

    func apply(to base: String, date: Date = .now) -> String {
        switch self {
        case .original: return base
        case .tagged: return "\(base) AUDORA"
        case .date:
            let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
            return String(format: "%@ %04d-%02d-%02d", base, parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    @ObservationIgnored private let store: UserDefaults

    var appearance: Appearance { didSet { store.set(appearance.rawValue, forKey: "appearance"); applyAppearance() } }
    var format: AudioFormat { didSet { store.set(format.rawValue, forKey: "format") } }
    var bitrate: Int { didSet { store.set(bitrate, forKey: "bitrate") } }
    var quality: EncodeQuality { didSet { store.set(quality.rawValue, forKey: "quality") } }
    var naming: NamingRule { didSet { store.set(naming.rawValue, forKey: "naming") } }

    init(store: UserDefaults = .standard) {
        self.store = store
        func read<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            store.string(forKey: key).flatMap(T.init(rawValue:)) ?? fallback
        }
        appearance = read("appearance", .system)
        format = read("format", .mp3)
        quality = read("quality", .best)
        naming = read("naming", .original)
        let saved = store.integer(forKey: "bitrate")
        bitrate = [128, 192, 256, 320].contains(saved) ? saved : 320
    }

    func newConversion(format: AudioFormat? = nil) -> ConversionSettings {
        ConversionSettings(format: format ?? self.format, bitrate: bitrate, quality: quality)
    }

    func applyAppearance() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = appearance.style }
        }
    }
}
