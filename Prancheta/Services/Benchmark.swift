import AppKit
import SwiftData
import SwiftUI

// Development only, like the --medir-desempenho command that runs it: it reads the
// decrypted history, and it keeps the released app free of this code.
#if DEBUG || DEV_TOOLS
/// Measure performance with the current database: `Prancheta --medir-desempenho`.
/// Use with PRANCHETA_STORE_DIR pointing to a test database.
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
            report.append(String(format: "   memory %@: %.0f MB", label, ProcessInfo.processInfo.physicalMemoryFootprintMB))
        }
        memory("at start")
        let context = measure("Open the database") { Persistence.container.mainContext }
        let count = (try? context.fetchCount(FetchDescriptor<ClipItem>())) ?? 0
        report.append("Items in the database: \(count)")

        // Real interface: the shelf in an invisible window.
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
            // Mouse scrolling: the same logic the monitor uses, on the real shelf.
            render()
            if let strip = PanelController.horizontalScrollView(in: view, atWindowPoint: NSPoint(x: 400, y: 100)) {
                let clip = strip.contentView
                let maxX = (strip.documentView?.frame.width ?? 0) - clip.bounds.width
                func x() -> Int { Int(clip.bounds.origin.x.rounded()) }
                report.append("Scroll: row found; scrollable width \(Int(maxX)) pt, start position \(x())")
                PanelController.scroll(strip, byVerticalDelta: -300)
                report.append("Scroll: wheel down (-300) → position \(x())  (expected 300)")
                PanelController.scroll(strip, byVerticalDelta: 120)
                report.append("Scroll: wheel up (+120) → position \(x())  (expected 180)")
                PanelController.scroll(strip, byVerticalDelta: 9999)
                report.append("Scroll: past the start → position \(x())  (expected 0)")
                PanelController.scroll(strip, byVerticalDelta: -99_999_999)
                report.append("Scroll: past the end → position \(x())  (expected \(Int(maxX)))")
                PanelController.scroll(strip, byVerticalDelta: 99_999_999)
            } else {
                report.append("Scroll: FAILED, row not found")
            }
            let hit = PanelController.horizontalScrollView(in: view, atWindowPoint: NSPoint(x: 400, y: 270))
            report.append("Scroll: point on the top bar (y=270) → \(hit == nil ? "ignored (right)" : "captured (wrong)")")
            memory("before drawing")
            measure("Draw the bar (first time)") { render() }
            memory("after drawing")
            measure("Draw again (no change)", repeat: 5) { render() }

            // In the app, the search index is built in the background after launch
            // (ClipboardMonitor.warmSearchIndexes); here, all at once for measurement.
            measure("Build the search index (in the background in the app)") {
                let all = (try? context.fetch(FetchDescriptor<ClipItem>())) ?? []
                for item in all { _ = item.searchIndex }
            }
            memory("after building the index")

            var typed = ""
            for character in "pedido" {
                typed.append(character)
                let text = typed
                measure("Type in search: \"\(text)\"") {
                    controller.state.search = text
                    render()
                }
                report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            }
            measure("Clear the search (back to the full list)") {
                controller.state.search = ""
                render()
            }
            report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            memory("right after clearing the search")

            // New paths for the windowed list: Favorites (predicate) and scrolling beyond the window.
            controller.state.board = .favorites
            measure("Favorites tab") { render() }
            report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            controller.state.board = .history
            render()
            for limit in [1200, 2000, 5000] {
                controller.state.displayLimit = limit
                measure("Scroll to \(limit) cards") { render() }
                report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            }
            controller.state.displayLimit = ShelfState.pageSize
            measure("Back to the start of the list") { render() }
            report[report.count - 1] += "   [\(controller.state.visibleIDs.count) cards]"
            for word in ["servidor", "zzz"] {
                var typed2 = ""
                for character in word {
                    typed2.append(character)
                    let text = typed2
                    let before = controller.state.currentID
                    measure("Type \"\(text)\"") {
                        controller.state.search = text
                        render()
                    }
                    report[report.count - 1] += controller.state.currentID != before ? "   ← selection changed" : ""
                }
                controller.state.search = ""
                render()
            }
            memory("after the first searches")
            // Extended use: 20 search rounds to see whether memory stabilizes.
            for round in 1...20 {
                for text in ["c", "cl", "cli", "clie", "client", "cliente", ""] {
                    autoreleasepool {
                        controller.state.search = text
                        render()
                    }
                }
                if round % 10 == 0 { memory("after \(round) extra rounds") }
            }
            measure("Arrow → (move selection)", repeat: 5) {
                controller.state.moveSelection(by: 1)
                render()
            }
            panel.orderOut(nil)
        }

        memory("BAR ONLY (like the real app)")
        // Cost of each new copy: the monitor prunes history after every saved item.
        memory("before pruning")
        _ = measure("Prune the history (runs on every copy)", repeat: 3) { ClipboardMonitor.shared.pruneHistory() }
        memory("after pruning")
        report.append("--- from here on, a second copy only to measure the filters ---")

        let all = measure("Load all items (like the @Query)") {
            (try? context.fetch(FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))) ?? []
        }
        memory("after loading")
        _ = measure("Read the text of all (first access)") { all.reduce(0) { $0 + $1.text.count } }
        memory("after reading the text")

        for search in ["a", "pedido", "pedido cliente", "app:Slack", "tipo:imagem", "data:semana erro",
                       "\"servidor deploy\"", "xyzinexistente"] {
            let matches = measure("Filter: \(search)", repeat: 5) { () -> Int in
                let query = SearchQuery.parse(search)
                return all.filter { query.matches($0) }.count
            }
            report[report.count - 1] += "   (\(matches) results)"
        }

        memory("after the searches")
        _ = measure("App list (app: suggestions)") {
            Dictionary(all.compactMap(\.sourceAppName).map { ($0, 1) }, uniquingKeysWith: +).count
        }
        _ = measure("List ids (compared on every change)", repeat: 5) { all.map(\.persistentModelID).count }

        let memory = ProcessInfo.processInfo.physicalMemoryFootprintMB
        report.append(String(format: "Memory used: %.0f MB", memory))
        print(report.joined(separator: "\n"))
    }
}

extension ProcessInfo {
    /// Physical memory used by the app (the number Activity Monitor shows).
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
#endif
