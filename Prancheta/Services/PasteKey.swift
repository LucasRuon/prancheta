import Carbon

/// Finds the key that types "v" while ⌘ is held in the current keyboard layout.
/// Key code 9 is the V position on the keyboard, but in layouts such as Dvorak
/// that position types K, so a fixed ⌘ + key 9 would send ⌘K instead of ⌘V.
enum PasteKey {
    /// The V position on ANSI and ISO keyboards.
    nonisolated static let vPosition: CGKeyCode = 9

    /// - Parameter translate: the character a key code types with ⌘ held, or `nil`.
    /// - Returns: key code 9 when it types "v", otherwise the first key that does.
    nonisolated static func keyCode(typing target: String = "v",
                                    translate: (CGKeyCode) -> String?) -> CGKeyCode? {
        if translate(vPosition)?.lowercased() == target { return vPosition }
        return (0..<128).map { CGKeyCode($0) }.first { translate($0)?.lowercased() == target }
    }

    /// The key code to post for ⌘V: from the current layout, then from the
    /// ASCII-capable layout, then the V position.
    nonisolated static func commandV() -> CGKeyCode {
        // Each copy returns a retained source: copy one only when it is needed.
        let copies: [() -> Unmanaged<TISInputSource>?] = [
            { TISCopyCurrentKeyboardLayoutInputSource() },
            { TISCopyCurrentASCIICapableKeyboardLayoutInputSource() },
        ]
        for copy in copies {
            guard let layout = copy()?.takeRetainedValue() else { continue }
            if let code = keyCode(translate: { character(for: $0, in: layout) }) { return code }
        }
        return vPosition
    }

    /// Character typed by a key with ⌘ held in the given layout.
    private nonisolated static func character(for keyCode: CGKeyCode, in source: TISInputSource) -> String? {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> String? in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            var deadKeys: UInt32 = 0
            var length = 0
            var characters = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8),
                                        UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                        &deadKeys, characters.count, &length, &characters)
            return status == noErr ? String(utf16CodeUnits: characters, count: length) : nil
        }
    }
}
