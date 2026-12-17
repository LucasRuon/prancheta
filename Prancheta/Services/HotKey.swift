import Carbon.HIToolbox

/// Global keyboard shortcut (works with any app in the foreground).
///
/// Uses the Carbon `RegisterEventHotKey` API: old, but still the
/// official way to register global shortcuts, requiring no permission.
final class HotKey {
    private var reference: EventHotKeyRef?
    private let id: UInt32

    private static var actions: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1
    private static var handlerInstalled = false

    /// - Parameters:
    ///   - keyCode: key code (e.g. `kVK_ANSI_V`).
    ///   - modifiers: Carbon combination (e.g. `cmdKey | shiftKey`).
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

    /// One handler receives all shortcuts and calls the right action by id.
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
            // Carbon events arrive on the main thread.
            MainActor.assumeIsolated { HotKey.actions[id]?() }
            return noErr
        }, 1, &eventType, nil, nil)
    }
}

/// Register the global shortcut for opening Prancheta from settings.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var hotKeys: [HotKey] = []
    private var suspended = false

    /// Read global shortcuts from settings and register them again.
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

    /// Disable the shortcut while the user records a new one (otherwise ⇧⌘V would open the shelf).
    func suspend() {
        suspended = true
        reload()
    }

    func resume() {
        suspended = false
        reload()
    }
}
