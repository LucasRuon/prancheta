import Foundation

func runBackupSafetyTests() {
    section("Backup: anexos")
    let manager = FileManager.default
    let base = manager.temporaryDirectory.appending(path: "prancheta-teste-\(UUID().uuidString)")
    let root = base.appending(path: "Prancheta Backup")
    let attachments = root.appending(path: "anexos")
    try? manager.createDirectory(at: attachments, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: base) }

    let secret = base.appending(path: "segredo.txt")
    try? Data("segredo".utf8).write(to: secret)
    try? Data("imagem".utf8).write(to: attachments.appending(path: "ABC-imagem"))
    try? manager.createSymbolicLink(at: attachments.appending(path: "link"), withDestinationURL: secret)

    func ok(_ relative: String) -> Bool { BackupSafety.attachmentURL(relative, in: root) != nil }
    expect(ok("anexos/ABC-imagem"), true, "anexo normal")
    expect(ok("anexos/nao-existe"), false, "anexo que não existe")
    expect(ok("../segredo.txt"), false, "sobe uma pasta")
    expect(ok("anexos/../../segredo.txt"), false, "sobe pelo anexos")
    expect(ok("anexos/" + String(repeating: "../", count: 20) + "etc/hosts"), false, "travessia longa")
    expect(ok("/etc/hosts"), false, "caminho absoluto")
    expect(ok("anexos/link"), false, "link simbólico")
    expect(ok("anexos"), false, "só a pasta")
    expect(ok("anexos/"), false, "nome vazio")

    // Pasta "anexos" que é um link para fora.
    let root2 = base.appending(path: "Outro Backup")
    try? manager.createDirectory(at: root2, withIntermediateDirectories: true)
    try? manager.createSymbolicLink(at: root2.appending(path: "anexos"), withDestinationURL: base)
    expect(BackupSafety.attachmentURL("anexos/segredo.txt", in: root2) != nil, false, "pasta anexos é link")

    // Anexo grande demais.
    let big = attachments.appending(path: "grande")
    manager.createFile(atPath: big.path, contents: nil)
    if let handle = try? FileHandle(forWritingTo: big) {
        try? handle.truncate(atOffset: UInt64(BackupSafety.maxAttachmentBytes + 1))
        try? handle.close()
    }
    expect(ok("anexos/grande"), false, "anexo acima do limite")
}
