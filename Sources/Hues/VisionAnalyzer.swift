import Foundation
import Vision
import ImageIO
import CoreGraphics

struct VisionAnalysis: Sendable {
    var text: String
    var textCoverage: Double
    var faceCount: Int
}

enum VisionAnalyzer {

    /// OCR + text coverage + face detection. Images are read from the original
    /// (downsampled), videos from the cached first-frame thumbnail.
    static func analyze(fileURL: URL, isVideo: Bool, thumbURL: URL) -> VisionAnalysis? {
        let primary = isVideo ? thumbURL : fileURL
        guard let image = downsampledImage(from: primary, maxPixel: 1600)
            ?? downsampledImage(from: thumbURL, maxPixel: 1600) else { return nil }

        let textRequest = VNRecognizeTextRequest()
        textRequest.recognitionLevel = .accurate
        textRequest.usesLanguageCorrection = false
        let faceRequest = VNDetectFaceRectanglesRequest()

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([textRequest, faceRequest])
        } catch {
            return nil
        }

        var pieces: [String] = []
        var coverage = 0.0
        for observation in textRequest.results ?? [] {
            if let candidate = observation.topCandidates(1).first, candidate.confidence > 0.3 {
                pieces.append(candidate.string)
            }
            coverage += Double(observation.boundingBox.width * observation.boundingBox.height)
        }
        return VisionAnalysis(
            text: pieces.joined(separator: " "),
            textCoverage: min(1, coverage),
            faceCount: faceRequest.results?.count ?? 0
        )
    }

    private static func downsampledImage(from url: URL, maxPixel: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
