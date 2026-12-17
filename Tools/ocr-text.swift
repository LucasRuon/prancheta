// Prints the text Vision recognizes in each image, for the interface language test
// (Tests/ui-language.sh).
//
// Usage: xcrun swiftc -O Tools/ocr-text.swift -o <bin> && <bin> image.png [image.png ...]
// Output: for each image, a line "== <path>" followed by one line per recognized text.
import AppKit
import Vision

for path in CommandLine.arguments.dropFirst() {
    print("== \(path)")
    guard let image = NSImage(contentsOfFile: path),
          let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        FileHandle.standardError.write(Data("cannot read \(path)\n".utf8))
        exit(1)
    }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Both languages, so accented Portuguese letters are read as they are.
    request.recognitionLanguages = ["pt-BR", "en-US"]
    request.usesLanguageCorrection = false
    do {
        try VNImageRequestHandler(cgImage: cgImage).perform([request])
    } catch {
        FileHandle.standardError.write(Data("OCR failed for \(path): \(error)\n".utf8))
        exit(1)
    }
    for observation in request.results ?? [] {
        if let text = observation.topCandidates(1).first?.string { print(text) }
    }
}
