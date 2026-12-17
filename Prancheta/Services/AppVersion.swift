import Foundation

/// Version number in `1.2.1` format (accepts a `v` prefix, as in `v1.2.1`).
/// Separate from the rest so it can be tested without the app.
nonisolated struct AppVersion: Comparable, CustomStringConvertible {
    let parts: [Int]

    init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        // Ignore anything after a hyphen (e.g. 1.3.0-beta).
        let numbers = text.split(separator: "-").first.map(String.init) ?? text
        let parsed = numbers.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parsed.isEmpty, !parsed.contains(nil) else { return nil }
        parts = parsed.compactMap { $0 }
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    /// `1.2` and `1.2.0` are the same version.
    static func == (a: AppVersion, b: AppVersion) -> Bool { a.padded(to: b) == b.padded(to: a) }

    static func < (a: AppVersion, b: AppVersion) -> Bool {
        a.padded(to: b).lexicographicallyPrecedes(b.padded(to: a))
    }

    private func padded(to other: AppVersion) -> [Int] {
        parts + Array(repeating: 0, count: max(0, other.parts.count - parts.count))
    }
}
