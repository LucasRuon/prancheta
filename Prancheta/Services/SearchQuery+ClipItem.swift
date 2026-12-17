import Foundation

extension SearchQuery {
    /// Check an item by reading only the fields used by search. Reading a SwiftData
    /// field has a cost; across thousands of items, that makes a difference.
    func matches(_ item: ClipItem) -> Bool {
        if !types.isEmpty, !matchesType(item.kind.rawValue, isSensitive: item.sensitiveKindRaw != nil) { return false }
        if !apps.isEmpty, !matchesApp(name: item.sourceAppName, bundleID: item.sourceAppBundleID) { return false }
        if !boards.isEmpty, !matchesBoard(names: item.pinboards.map(\.name)) { return false }
        if !dateRanges.isEmpty, !matchesDate(item.createdAt) { return false }
        guard hasTerms else { return true }
        return matchesTerms(inIndex: item.searchIndex)
    }
}
