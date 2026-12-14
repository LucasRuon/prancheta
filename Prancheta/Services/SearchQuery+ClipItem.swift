import Foundation

extension SearchQuery {
    /// Confere um item lendo só os campos que a busca usa. Ler um campo do
    /// SwiftData tem custo; em milhares de itens, isso faz diferença.
    func matches(_ item: ClipItem) -> Bool {
        if !types.isEmpty, !matchesType(item.kind.rawValue, isSensitive: item.sensitiveKindRaw != nil) { return false }
        if !apps.isEmpty, !matchesApp(name: item.sourceAppName, bundleID: item.sourceAppBundleID) { return false }
        if !boards.isEmpty, !matchesBoard(names: item.pinboards.map(\.name)) { return false }
        if !dateRanges.isEmpty, !matchesDate(item.createdAt) { return false }
        guard hasTerms else { return true }
        let index = item.searchIndex
        return matchesTerms(inIndex: index.isEmpty
            ? SearchQuery.buildIndex([item.text, item.title, item.sourceAppName, item.linkTitle, item.ocrText])
            : index)
    }
}
