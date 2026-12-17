import Foundation
import SwiftUI

/// "12 items" — count formatted with the system number format.
func itemCountLabel(_ n: Int) -> String {
    let num = n.formatted()
    return n == 1 ? "\(num) item" : "\(num) items"
}

enum ColorBin: String, CaseIterable, Codable, Identifiable {
    case red, orange, yellow, green, cyan, blue, purple, pink, brown, white, gray, black

    var id: String { rawValue }

    var label: String {
        switch self {
        case .red:    return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green:  return "Green"
        case .cyan:   return "Cyan"
        case .blue:   return "Blue"
        case .purple: return "Purple"
        case .pink:   return "Pink"
        case .brown:  return "Brown"
        case .white:  return "White"
        case .gray:   return "Gray"
        case .black:  return "Black"
        }
    }

    var displayColor: Color {
        switch self {
        case .red:    return Color(red: 0.91, green: 0.26, blue: 0.21)
        case .orange: return Color(red: 0.96, green: 0.55, blue: 0.14)
        case .yellow: return Color(red: 0.98, green: 0.83, blue: 0.15)
        case .green:  return Color(red: 0.30, green: 0.72, blue: 0.32)
        case .cyan:   return Color(red: 0.15, green: 0.70, blue: 0.72)
        case .blue:   return Color(red: 0.22, green: 0.47, blue: 0.91)
        case .purple: return Color(red: 0.55, green: 0.34, blue: 0.85)
        case .pink:   return Color(red: 0.95, green: 0.48, blue: 0.72)
        case .brown:  return Color(red: 0.55, green: 0.38, blue: 0.24)
        case .white:  return Color(red: 0.97, green: 0.97, blue: 0.96)
        case .gray:   return Color(red: 0.58, green: 0.58, blue: 0.58)
        case .black:  return Color(red: 0.12, green: 0.12, blue: 0.12)
        }
    }
}

struct PaletteColor: Codable, Hashable {
    var hex: String
    var weight: Double
}

enum KindFilter: String, CaseIterable, Identifiable {
    case all, images, videos
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "All"
        case .images: return "Images"
        case .videos: return "Videos"
        }
    }
}

enum OrientationFilter: String, CaseIterable, Identifiable {
    case all, landscape, portrait, square
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "All"
        case .landscape: return "Landscape"
        case .portrait: return "Portrait"
        case .square: return "Square"
        }
    }
}

enum ChromaFilter: String, CaseIterable, Identifiable {
    case all, colorful, mono
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "All"
        case .colorful: return "Colorful"
        case .mono: return "Black & White"
        }
    }
}

enum TextFilter: String, CaseIterable, Identifiable {
    case all, textHeavy, littleText
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "All"
        case .textHeavy: return "Text-heavy"
        case .littleText: return "Little or no text"
        }
    }
}

enum PeopleFilter: String, CaseIterable, Identifiable {
    case all, withPeople, withoutPeople
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "All"
        case .withPeople: return "With people"
        case .withoutPeople: return "Without people"
        }
    }
}

enum SortKey: String, CaseIterable, Identifiable {
    case dateAdded, dateModified, fileSize, color

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dateAdded: return "Date Added"
        case .dateModified: return "Date Modified"
        case .fileSize: return "Size"
        case .color: return "Color"
        }
    }

    var defaultAscending: Bool {
        switch self {
        case .dateAdded, .dateModified, .fileSize: return false
        case .color: return true
        }
    }
}

struct ImageRecord: Codable, Identifiable, Hashable {
    var path: String
    var mtime: Double
    var isVideo: Bool
    /// Weight (0–1 share of pixels) per color bin, only bins above a minimum are stored.
    var weights: [String: Double]
    var dominantHex: String
    /// Top representative colors; nil for records created before palette support (migrated on launch).
    var palette: [PaletteColor]?
    /// Date the file was added to the folder (falls back to mtime when unavailable).
    var added: Double?
    var fileSize: Int?
    /// Thumbnail pixel dimensions — preserve the original's aspect ratio.
    var thumbW: Int?
    var thumbH: Int?
    /// Vision pass results; nil = not yet processed.
    var ocrText: String?
    var textCoverage: Double?
    var faceCount: Int?

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }
    var fileName: String { (path as NSString).lastPathComponent }
    var ext: String { (path as NSString).pathExtension.lowercased() }

    var ratio: Double? {
        guard let w = thumbW, let h = thumbH, h > 0 else { return nil }
        return Double(w) / Double(h)
    }

    var tooltip: String {
        var parts = [fileName]
        if let size = fileSize {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
        }
        return parts.joined(separator: " · ")
    }

    func matches(_ bin: ColorBin) -> Bool {
        (weights[bin.rawValue] ?? 0) >= LibraryModel.filterThreshold
    }

    /// True when the image is (nearly) achromatic — black, white and gray cover ≥ 90 % of pixels.
    var isMono: Bool {
        let achromatic = (weights[ColorBin.black.rawValue] ?? 0)
            + (weights[ColorBin.white.rawValue] ?? 0)
            + (weights[ColorBin.gray.rawValue] ?? 0)
        return achromatic >= 0.9
    }

    func matchesOrientation(_ filter: OrientationFilter) -> Bool {
        guard filter != .all else { return true }
        guard let ratio else { return false }
        switch filter {
        case .landscape: return ratio > 1.05
        case .portrait: return ratio < 0.95
        case .square: return (0.95...1.05).contains(ratio)
        case .all: return true
        }
    }

    func matchesText(_ filter: TextFilter) -> Bool {
        guard filter != .all else { return true }
        guard let coverage = textCoverage else { return false }
        return filter == .textHeavy ? coverage >= 0.10 : coverage < 0.02
    }

    func matchesPeople(_ filter: PeopleFilter) -> Bool {
        guard filter != .all else { return true }
        guard let count = faceCount else { return false }
        return filter == .withPeople ? count > 0 : count == 0
    }

    /// Smallest perceptual distance from `target` to this image's palette, or nil if no color data.
    func minDistance(toLab target: (l: Double, a: Double, b: Double)) -> Double? {
        var best: Double?
        let colors = (palette?.filter { $0.weight >= 0.04 }.map(\.hex)) ?? [dominantHex]
        for hex in colors {
            guard let lab = ColorAnalyzer.lab(hex: hex) else { continue }
            let d = ColorAnalyzer.deltaE(lab, target)
            if best == nil || d < best! { best = d }
        }
        return best
    }
}

struct LibraryIndex: Codable {
    var folderPath: String
    var records: [ImageRecord]
}
