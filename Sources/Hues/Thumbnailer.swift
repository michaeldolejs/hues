import Foundation
import QuickLookThumbnailing
import ImageIO
import UniformTypeIdentifiers

enum ThumbnailError: Error {
    case generationFailed
    case encodingFailed
}

enum Thumbnailer {

    /// QuickLook handles images and videos (first frame) uniformly,
    /// and can pull thumbnails for File Provider (Dropbox online-only) items.
    static func generate(for url: URL, maxPixel: CGFloat = 400) async throws -> CGImage {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: maxPixel, height: maxPixel),
            scale: 1,
            representationTypes: .thumbnail
        )
        let rep = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        return rep.cgImage
    }

    static func saveJPEG(_ image: CGImage, to url: URL, quality: Double = 0.8) throws {
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.jpeg.identifier as CFString, 1, nil
        ) else { throw ThumbnailError.encodingFailed }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, image, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ThumbnailError.encodingFailed }
    }
}
