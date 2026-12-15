import AppKit
import SwiftData
import SwiftUI

/// Mede o desempenho com o banco atual: `Prancheta --medir-desempenho`.
/// Use com PRANCHETA_STORE_DIR apontando para um banco de teste.
enum Benchmark {
    static func run() {
        var report: [String] = []
        func measure<T>(_ label: String, repeat times: Int = 1, _ work: () -> T) -> T {
            var result: T!
            var samples: [Double] = []
            for _ in 0..<times {
                let start = ContinuousClock.now
                autoreleasepool { result = work() }
                let elapsed = ContinuousClock.now - start
                samples.append(Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000)
            }
            let median = samples.sorted()[samples.count / 2]
            report.append(String(format: "%-52@ %8.1f ms", label as NSString, median))
            return result
        }

        func memory(_ label: String) {
            report.append(String(format: "   memória %@: %.0f MB", label, ProcessInfo.processInfo.physicalMemoryFootprintMB))
        }
        memory("no início")
        let context = measure("Abrir o banco") { Persistence.container.mainContext }
        let count = (try? context.fetchCount(FetchDescriptor<ClipItem>())) ?? 0
        report.append("Itens no banco: \(count)")

        // Interface de verdade: a barra numa janela invisível.
        let controller = PanelController.shared
        controller.setup()
        if let panel = controller.panelForBenchmark, let view = panel.contentView {
            panel.setFrame(NSRect(x: 0, y: 0, width: 1600, height: PanelController.panelHeight), display: false)
            panel.alphaValue = 0
            panel.ignoresMouseEvents = true
            panel.orderFrontRegardless()

            func render() {
                view.needsLayout = true
                view.layoutSubtreeIfNeeded()
                view.displayIfNeeded()
                CATransaction.flush()
            }
            // Rolagem do mouse: a mesma lógica que o monitor usa, na barra de verdade.
            render()
            if let strip = PanelController.horizontalScrollView(in: view, atWindowPoint: NSPoint(x: 400, y: 100)) {
                let clip = strip.contentView
                let maxX = (strip.documentView?.frame.width ?? 0) - clip.bounds.width
                func x() -> Int { Int(clip.bounds.origin.x.rounded()) }
                report.append("Rolagem: fileira achada; largura rolável \(Int(maxX)) pt, posição inicial \(x())")
                PanelController.scroll(strip, byVerticalDelta: -300)
                report.append("Rolagem: roda para baixo (-300) → posição \(x())  (esperado 300)")
                PanelController.scroll(strip, byVerticalDelta: 120)
                report.append("Rolagem: roda para cima (+120) → posição \(x())  (esperado 180)")
                PanelController.scroll(strip, byVerticalDelta: 9999)
                report.append("Rolagem: passou do início → posição \(x())  (esperado 0)")
                PanelController.scroll(strip, byVerticalDelta: -99_999_999)
                report.append("Rolagem: passou do fim → posição \(x())  (esperado \(Int(maxX)))")
                PanelController.scroll(strip, byVerticalDelta: 99_999_999)
            } else {
                report.append("Rolagem: FALHOU, fileira não encontrada")
            }
            let hit = PanelController.horizontalScrollView(in: view, atWindowPoint: NSPoint(x: 400, y: 270))
            report.append("Rolagem: ponto na barra de cima (y=270) → \(hit == nil ? "ignorado (certo)" : "capturado (errado)")")
            memory("antes de desenhar")
            measure("Desenhar a barra (primeira vez)") { render() }
            memory("depois de desenhar")
            measure("Desenhar de novo (sem mudança)", repeat: 5) { render() }

            // No app, o índice de busca é montado em segundo plano depois de abrir
            // (ClipboardMonitor.warmSearchIndexes); aqui, de uma vez, para medir.
            measure("Montar o índice de busca (em segundo plano no app)") {
                let all = (try? context.fetch(FetchDescriptor<ClipItem>())) ?? []
                for item in all { _ = item.searchIndex }
            }
            memory("depois de montar o índice")

            var typed = ""
            for character in "pedido" {
                typed.append(character)
                let text = typed
                measure("Digitar na busca: \"\(text)\"") {
                    controller.state.search = text
                    render()
                }
                report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            }
            measure("Apagar a busca (voltar à lista inteira)") {
                controller.state.search = ""
                render()
            }
            report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            memory("logo depois de apagar a busca")

            // Caminhos novos da lista em janela: Favoritos (predicado) e rolagem além da janela.
            controller.state.board = .favorites
            measure("Aba Favoritos") { render() }
            report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            controller.state.board = .history
            render()
            for limit in [1200, 2000, 5000] {
                controller.state.displayLimit = limit
                measure("Rolar até \(limit) cards") { render() }
                report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            }
            controller.state.displayLimit = ShelfState.pageSize
            measure("Voltar ao início da lista") { render() }
            report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            for word in ["servidor", "zzz"] {
                var typed2 = ""
                for character in word {
                    typed2.append(character)
                    let text = typed2
                    let before = controller.state.currentID
                    measure("Digitar \"\(text)\"") {
                        controller.state.search = text
                        render()
                    }
                    report[report.count - 1] += controller.state.currentID != before ? "   ← seleção mudou" : ""
                }
                controller.state.search = ""
                render()
            }
            memory("depois das primeiras buscas")
            // Uso prolongado: 20 rodadas de busca, para ver se a memória estabiliza.
            for round in 1...20 {
                for text in ["c", "cl", "cli", "clie", "client", "cliente", ""] {
                    autoreleasepool {
                        controller.state.search = text
                        render()
                    }
                }
                if round % 10 == 0 { memory("depois de \(round) rodadas extras") }
            }
            measure("Seta → (mover seleção)", repeat: 5) {
                controller.state.moveSelection(by: 1)
                render()
            }
            panel.orderOut(nil)
        }

        memory("SÓ COM A BARRA (como o app real)")
        // Custo de cada cópia nova: o monitor poda o histórico a cada item guardado.
        memory("antes da poda")
        _ = measure("Poda do histórico (roda a cada cópia)", repeat: 3) { ClipboardMonitor.shared.pruneHistory() }
        memory("depois da poda")
        report.append("--- daqui em diante, uma segunda cópia só para medir os filtros ---")

        let all = measure("Carregar todos os itens (como o @Query)") {
            (try? context.fetch(FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))) ?? []
        }
        memory("depois de carregar")
        _ = measure("Ler texto de todos (primeiro acesso)") { all.reduce(0) { $0 + $1.text.count } }
        memory("depois de ler o texto")

        for search in ["a", "pedido", "pedido cliente", "app:Slack", "tipo:imagem", "data:semana erro",
                       "\"servidor deploy\"", "xyzinexistente"] {
            let matches = measure("Filtrar: \(search)", repeat: 5) { () -> Int in
                let query = SearchQuery.parse(search)
                return all.filter { query.matches($0) }.count
            }
            report[report.count - 1] += "   (\(matches) resultados)"
        }

        memory("depois das buscas")
        _ = measure("Lista de apps (sugestões do app:)") {
            Dictionary(all.compactMap(\.sourceAppName).map { ($0, 1) }, uniquingKeysWith: +).count
        }
        _ = measure("Ids da lista (comparação a cada mudança)", repeat: 5) { all.map(\.persistentModelID).count }

        let memory = ProcessInfo.processInfo.physicalMemoryFootprintMB
        report.append(String(format: "Memória usada: %.0f MB", memory))
        print(report.joined(separator: "\n"))
    }
}

extension ProcessInfo {
    /// Memória física usada pelo app (o número que o Monitor de Atividade mostra).
    var physicalMemoryFootprintMB: Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
