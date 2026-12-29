import Foundation

enum FileNaming {
    /// Removes characters that can’t be in a file name.
    static func sanitize(_ name: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters).union(.newlines)
        var clean = name.components(separatedBy: bad).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasPrefix(".") { clean.removeFirst() }
        while clean.utf8.count > 200 { clean.removeLast() }
        return clean.isEmpty ? "Audio" : clean
    }

    /// Never overwrites: adds " 2", " 3" and so on when the name is taken.
    static func uniqueURL(in folder: URL, name: String, ext: String) -> URL {
        let base = sanitize(name)
        var url = folder.appendingPathComponent("\(base).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) \(n).\(ext)")
            n += 1
        }
        return url
    }
}
