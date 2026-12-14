import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Converte imagens para HEIC, o formato que o iPhone usa nas fotos. Ele
/// ocupa uns 80% menos que PNG com perda de qualidade imperceptível em prints.
enum ImageCompressor {
    /// Compacta conforme a qualidade escolhida. Se o resultado não for menor,
    /// devolve o original.
    static func compress(_ data: Data, quality: ImageQuality) -> Data {
        guard quality != .original, !isHEIF(data),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = makeImage(from: source, maxPixels: quality.maxPixels),
              let heic = encodeHEIC(image, quality: quality.compression)
        else { return data }
        return heic.count < data.count ? heic : data
    }

    /// Imagem reduzida para no máximo `maxPixels` no lado maior, em HEIC.
    /// Usada nas prévias de links.
    static func thumbnailHEIC(_ data: Data, maxPixels: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = makeImage(from: source, maxPixels: maxPixels)
        else { return nil }
        return encodeHEIC(image, quality: 0.75)
    }

    /// HEIC/HEIF começam com "ftyp" a partir do 5º byte.
    static func isHEIF(_ data: Data) -> Bool {
        data.count > 12 && data.subdata(in: 4..<8) == Data("ftyp".utf8)
    }

    private static func makeImage(from source: CGImageSource, maxPixels: Int?) -> CGImage? {
        guard let maxPixels, needsResize(source, maxPixels: maxPixels) else {
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func needsResize(_ source: CGImageSource, maxPixels: Int) -> Bool {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return false }
        return max(width, height) > maxPixels
    }

    private static func encodeHEIC(_ image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.heic.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image,
                                   [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
