import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Convert images to HEIC, the format iPhone uses for photos. It
/// uses about 80% less space than PNG with imperceptible quality loss in screenshots.
enum ImageCompressor {
    /// Compress at the selected quality. If the result is not smaller,
    /// return the original.
    static func compress(_ data: Data, quality: ImageQuality) -> Data {
        guard quality != .original, !isHEIF(data),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = makeImage(from: source, maxPixels: quality.maxPixels),
              let heic = encodeHEIC(image, quality: quality.compression)
        else { return data }
        return heic.count < data.count ? heic : data
    }

    /// Image reduced to at most `maxPixels` on the longer side, in HEIC.
    /// Used for link previews.
    static func thumbnailHEIC(_ data: Data, maxPixels: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = makeImage(from: source, maxPixels: maxPixels)
        else { return nil }
        return encodeHEIC(image, quality: 0.75)
    }

    /// HEIC/HEIF start with "ftyp" at the fifth byte.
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
