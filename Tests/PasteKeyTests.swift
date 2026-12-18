import CoreGraphics

func runPasteKeyTests() {
    section("Paste key")

    // Characters typed with ⌘ held, by key code, in a few layouts.
    let qwerty: [CGKeyCode: String] = [9: "v", 47: "."]
    let dvorak: [CGKeyCode: String] = [9: "k", 47: "v"]
    let noLatin: [CGKeyCode: String] = [9: "м", 47: "ю"]
    let uppercase: [CGKeyCode: String] = [9: "V"]

    expect(PasteKey.keyCode(translate: { qwerty[$0] }), 9, "QWERTY: V position")
    expect(PasteKey.keyCode(translate: { dvorak[$0] }), 47, "Dvorak: the key that types v, not ⌘K")
    expect(PasteKey.keyCode(translate: { noLatin[$0] }), nil, "layout without v: no key (falls back)")
    expect(PasteKey.keyCode(translate: { uppercase[$0] }), 9, "uppercase V counts as v")
    expect(PasteKey.commandV() < 128, true, "current layout gives a valid key code")
}
