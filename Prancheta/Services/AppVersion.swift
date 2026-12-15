import Foundation

/// Número de versão no formato `1.2.1` (aceita o prefixo `v`, como em `v1.2.1`).
/// Fica separado do resto para poder ser testado sem o app.
nonisolated struct AppVersion: Comparable, CustomStringConvertible {
    let parts: [Int]

    init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        // Ignora o que vem depois de um hífen (ex.: 1.3.0-beta).
        let numbers = text.split(separator: "-").first.map(String.init) ?? text
        let parsed = numbers.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parsed.isEmpty, !parsed.contains(nil) else { return nil }
        parts = parsed.compactMap { $0 }
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    /// `1.2` e `1.2.0` são a mesma versão.
    static func == (a: AppVersion, b: AppVersion) -> Bool { a.padded(to: b) == b.padded(to: a) }

    static func < (a: AppVersion, b: AppVersion) -> Bool {
        a.padded(to: b).lexicographicallyPrecedes(b.padded(to: a))
    }

    private func padded(to other: AppVersion) -> [Int] {
        parts + Array(repeating: 0, count: max(0, other.parts.count - parts.count))
    }
}
