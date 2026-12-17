import Foundation

func runBackupSafetyTests() {
    section("Backup: attachments")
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
    expect(ok("anexos/ABC-imagem"), true, "regular attachment")
    expect(ok("anexos/nao-existe"), false, "missing attachment")
    expect(ok("../segredo.txt"), false, "goes up one folder")
    expect(ok("anexos/../../segredo.txt"), false, "traverses through attachments")
    expect(ok("anexos/" + String(repeating: "../", count: 20) + "etc/hosts"), false, "long traversal")
    expect(ok("/etc/hosts"), false, "absolute path")
    expect(ok("anexos/link"), false, "symbolic link")
    expect(ok("anexos"), false, "folder only")
    expect(ok("anexos/"), false, "empty name")

    // An "anexos" folder that links outside.
    let root2 = base.appending(path: "Outro Backup")
    try? manager.createDirectory(at: root2, withIntermediateDirectories: true)
    try? manager.createSymbolicLink(at: root2.appending(path: "anexos"), withDestinationURL: base)
    expect(BackupSafety.attachmentURL("anexos/segredo.txt", in: root2) != nil, false, "attachments folder is a link")

    // Oversized attachment.
    let big = attachments.appending(path: "grande")
    manager.createFile(atPath: big.path, contents: nil)
    if let handle = try? FileHandle(forWritingTo: big) {
        try? handle.truncate(atOffset: UInt64(BackupSafety.maxAttachmentBytes + 1))
        try? handle.close()
    }
    expect(ok("anexos/grande"), false, "attachment over the limit")
}
