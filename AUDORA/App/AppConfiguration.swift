import Foundation

enum AppConfiguration {
    static let name = "AUDORA"
    static let tagline = "Your media. Your format."
    static let sourceCode = URL(string: "https://github.com/buddhalimbu/audora")!
    static let lameSite = URL(string: "https://lame.sourceforge.io")!

    static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
