import Foundation
import SwiftData

/// Uma coleção de itens com nome e cor ("Links úteis", "Senhas de teste"...).
/// Itens em pinboards não são apagados quando o histórico passa do limite.
@Model
final class Pinboard {
    var name: String = ""
    var colorHex: String = PinboardPalette.colors[0]
    var createdAt: Date = Date.now
    var items: [ClipItem] = []

    init(name: String, colorHex: String) {
        self.name = name
        self.colorHex = colorHex
    }
}

nonisolated enum PinboardPalette {
    static let colors = [
        "#FF453A", "#FF9F0A", "#FFD60A", "#32D74B",
        "#64D2FF", "#0A84FF", "#BF5AF2", "#FF375F", "#8E8E93",
    ]
    static let names = [
        "Vermelho", "Laranja", "Amarelo", "Verde",
        "Azul-claro", "Azul", "Roxo", "Rosa", "Cinza",
    ]
}
