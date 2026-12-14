// Ajudante do conversor `paste-para-prancheta.py`.
//
// Compilado junto com SensitiveDetector.swift e ImageCompressor.swift, para
// que o histórico importado passe pelas MESMAS regras do app:
//
//   paste-ajudante sensivel          lê um JSON [texto, ...] no stdin e escreve
//                                    [tipo|null, ...] no stdout
//   paste-ajudante heic <pasta>      comprime em HEIC (qualidade "Alta") cada
//                                    arquivo da pasta, quando fica menor
import Foundation

/// Mesmos valores de `ImageQuality` em AppSettings.swift (que depende de SwiftUI).
enum ImageQuality {
    case original, high, economy
    var maxPixels: Int? { self == .economy ? 2000 : nil }
    var compression: Double { self == .economy ? 0.75 : 0.8 }
}

let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    FileHandle.standardError.write(Data("uso: paste-ajudante sensivel | heic <pasta>\n".utf8))
    exit(2)
}

switch arguments[1] {
case "sensivel":
    let input = FileHandle.standardInput.readDataToEndOfFile()
    let texts = (try? JSONDecoder().decode([String].self, from: input)) ?? []
    let kinds: [String?] = texts.map { SensitiveDetector.detect($0)?.rawValue }
    let output = try JSONEncoder().encode(kinds)
    FileHandle.standardOutput.write(output)

case "heic":
    guard arguments.count >= 3 else { exit(2) }
    let folder = URL(fileURLWithPath: arguments[2], isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    var before = 0, after = 0, converted = 0
    for file in files {
        guard let data = try? Data(contentsOf: file) else { continue }
        let small = ImageCompressor.compress(data, quality: .high)
        before += data.count
        after += small.count
        if small.count < data.count { converted += 1; try small.write(to: file) }
    }
    print("{\"arquivos\":\(files.count),\"convertidos\":\(converted),\"antes\":\(before),\"depois\":\(after)}")

default:
    exit(2)
}
