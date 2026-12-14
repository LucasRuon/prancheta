import Carbon.HIToolbox

/// Atalho de teclado global (funciona com qualquer app na frente).
///
/// Usa a API Carbon `RegisterEventHotKey`: é antiga, mas ainda é o jeito
/// oficial de registrar atalhos globais e não pede permissão nenhuma.
final class HotKey {
    private var reference: EventHotKeyRef?
    private let id: UInt32

    private static var actions: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1
    private static var handlerInstalled = false

    /// - Parameters:
    ///   - keyCode: código da tecla (ex.: `kVK_ANSI_V`).
    ///   - modifiers: combinação Carbon (ex.: `cmdKey | shiftKey`).
    init(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        Self.installHandlerIfNeeded()

        id = Self.nextID
        Self.nextID += 1
        Self.actions[id] = action

        let hotKeyID = EventHotKeyID(signature: OSType(0x4D50_5354), id: id) // "MPST"
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID,
                            GetEventDispatcherTarget(), 0, &reference)
    }

    func unregister() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        Self.actions[id] = nil
    }

    /// Um único tratador recebe todos os atalhos e chama a ação certa pelo id.
    private static func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ -> OSStatus in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let id = hotKeyID.id
            // Eventos Carbon chegam na main thread.
            MainActor.assumeIsolated { HotKey.actions[id]?() }
            return noErr
        }, 1, &eventType, nil, nil)
    }
}

/// Registra o atalho global de abrir a Prancheta a partir das configurações.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var hotKeys: [HotKey] = []
    private var suspended = false

    /// Lê os atalhos globais das configurações e registra de novo.
    func reload() {
        hotKeys.forEach { $0.unregister() }
        hotKeys.removeAll()
        guard !suspended else { return }

        if let shortcut = AppSettings.shortcut(for: .activate) {
            hotKeys.append(HotKey(keyCode: Int(shortcut.keyCode), modifiers: shortcut.carbonModifiers) {
                PanelController.shared.toggle()
            })
        }
        if let shortcut = AppSettings.shortcut(for: .stack) {
            hotKeys.append(HotKey(keyCode: Int(shortcut.keyCode), modifiers: shortcut.carbonModifiers) {
                StackController.shared.toggle()
            })
        }
    }

    /// Desliga o atalho enquanto o usuário grava um novo (senão ⇧⌘V abriria a barra).
    func suspend() {
        suspended = true
        reload()
    }

    func resume() {
        suspended = false
        reload()
    }
}
