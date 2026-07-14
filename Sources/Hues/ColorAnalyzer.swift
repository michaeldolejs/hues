import Foundation
import CoreGraphics

struct ColorAnalysis {
    var weights: [String: Double]
    var dominantHex: String
    var palette: [PaletteColor]
}

enum ColorAnalyzer {

    /// Downscales the image to a small grid and classifies each pixel into a color bin.
    static func analyze(_ image: CGImage) -> ColorAnalysis {
        let w = 32, h = 32
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buf, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return ColorAnalysis(weights: [:], dominantHex: "#888888", palette: [])
        }
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))

        var counts: [ColorBin: Int] = [:]
        var sums: [ColorBin: (r: Double, g: Double, b: Double)] = [:]
        var buckets: [Int: (count: Int, r: Double, g: Double, b: Double)] = [:]
        var total = 0

        for i in stride(from: 0, to: buf.count, by: 4) {
            let a = Double(buf[i + 3])
            if a < 64 { continue } // ignore (mostly) transparent pixels
            // un-premultiply
            let r = min(1, Double(buf[i]) / a)
            let g = min(1, Double(buf[i + 1]) / a)
            let b = min(1, Double(buf[i + 2]) / a)
            let bin = classify(r: r, g: g, b: b)
            counts[bin, default: 0] += 1
            let s = sums[bin] ?? (0, 0, 0)
            sums[bin] = (s.r + r, s.g + g, s.b + b)
            // 16-level RGB histogram for palette extraction
            let key = (Int(r * 15) << 8) | (Int(g * 15) << 4) | Int(b * 15)
            let bk = buckets[key] ?? (0, 0, 0, 0)
            buckets[key] = (bk.count + 1, bk.r + r, bk.g + g, bk.b + b)
            total += 1
        }

        guard total > 0 else { return ColorAnalysis(weights: [:], dominantHex: "#888888", palette: []) }

        var weights: [String: Double] = [:]
        for (bin, count) in counts {
            let weight = Double(count) / Double(total)
            if weight >= 0.03 { weights[bin.rawValue] = weight }
        }

        var dominantHex = "#888888"
        if let top = counts.max(by: { $0.value < $1.value }), let s = sums[top.key] {
            let n = Double(top.value)
            dominantHex = String(
                format: "#%02X%02X%02X",
                Int(s.r / n * 255), Int(s.g / n * 255), Int(s.b / n * 255)
            )
        }
        let palette = extractPalette(from: buckets, total: total)
        return ColorAnalysis(weights: weights, dominantHex: dominantHex, palette: palette)
    }

    /// Merges histogram buckets into up to 8 representative palette colors.
    private static func extractPalette(
        from buckets: [Int: (count: Int, r: Double, g: Double, b: Double)],
        total: Int
    ) -> [PaletteColor] {
        let sorted = buckets.values.sorted { $0.count > $1.count }
        var entries: [(lab: (l: Double, a: Double, b: Double), r: Double, g: Double, b: Double, count: Int)] = []
        for bucket in sorted {
            let n = Double(bucket.count)
            let mean = (r: bucket.r / n, g: bucket.g / n, b: bucket.b / n)
            let lab = self.lab(r: mean.r, g: mean.g, b: mean.b)
            if let idx = entries.firstIndex(where: { deltaE($0.lab, lab) < 16 }) {
                var e = entries[idx]
                let w0 = Double(e.count), w1 = Double(bucket.count), w = w0 + w1
                e.r = (e.r * w0 + mean.r * w1) / w
                e.g = (e.g * w0 + mean.g * w1) / w
                e.b = (e.b * w0 + mean.b * w1) / w
                e.lab = self.lab(r: e.r, g: e.g, b: e.b)
                e.count += bucket.count
                entries[idx] = e
            } else if entries.count < 8 {
                entries.append((lab, mean.r, mean.g, mean.b, bucket.count))
            }
        }
        return entries
            .map {
                PaletteColor(
                    hex: String(format: "#%02X%02X%02X", Int($0.r * 255), Int($0.g * 255), Int($0.b * 255)),
                    weight: Double($0.count) / Double(total)
                )
            }
            .filter { $0.weight >= 0.02 }
            .sorted { $0.weight > $1.weight }
    }

    /// Sort key for rainbow ordering: chromatic colors by hue (0–360),
    /// achromatic ones after, from white to black.
    static func hueKey(hex: String) -> Double {
        guard let c = parseHex(hex) else { return 500 }
        let mx = max(c.r, c.g, c.b)
        let mn = min(c.r, c.g, c.b)
        let v = mx
        let d = mx - mn
        let s = mx == 0 ? 0 : d / mx
        if s < 0.13 || v < 0.16 { return 361 + (1 - v) * 40 }
        var hue = 0.0
        if d > 0 {
            if mx == c.r { hue = (c.g - c.b) / d; if hue < 0 { hue += 6 } }
            else if mx == c.g { hue = (c.b - c.r) / d + 2 }
            else { hue = (c.r - c.g) / d + 4 }
            hue *= 60
        }
        return hue
    }

    // MARK: - Color math (sRGB → Lab, CIE76 deltaE)

    static func parseHex(_ hex: String) -> (r: Double, g: Double, b: Double)? {
        let cleaned = hex.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        return (
            Double((value >> 16) & 0xFF) / 255,
            Double((value >> 8) & 0xFF) / 255,
            Double(value & 0xFF) / 255
        )
    }

    static func lab(r: Double, g: Double, b: Double) -> (l: Double, a: Double, b: Double) {
        func linear(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let rl = linear(r), gl = linear(g), bl = linear(b)
        // sRGB → XYZ (D65)
        let x = (0.4124 * rl + 0.3576 * gl + 0.1805 * bl) / 0.95047
        let y = 0.2126 * rl + 0.7152 * gl + 0.0722 * bl
        let z = (0.0193 * rl + 0.1192 * gl + 0.9505 * bl) / 1.08883
        func f(_ t: Double) -> Double {
            t > 0.008856 ? pow(t, 1.0 / 3.0) : (7.787 * t + 16.0 / 116.0)
        }
        let fx = f(x), fy = f(y), fz = f(z)
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    static func lab(hex: String) -> (l: Double, a: Double, b: Double)? {
        guard let rgb = parseHex(hex) else { return nil }
        return lab(r: rgb.r, g: rgb.g, b: rgb.b)
    }

    static func deltaE(
        _ a: (l: Double, a: Double, b: Double),
        _ b: (l: Double, a: Double, b: Double)
    ) -> Double {
        let dl = a.l - b.l, da = a.a - b.a, db = a.b - b.b
        return (dl * dl + da * da + db * db).squareRoot()
    }

    /// HSV-based classification. Thresholds are intentionally simple and tunable.
    static func classify(r: Double, g: Double, b: Double) -> ColorBin {
        let mx = max(r, g, b)
        let mn = min(r, g, b)
        let v = mx
        let d = mx - mn
        let s = mx == 0 ? 0 : d / mx

        // achromatic
        if v < 0.16 { return .black }
        if s < 0.13 {
            if v > 0.85 { return .white }
            if v < 0.28 { return .black }
            return .gray
        }

        var hue = 0.0
        if d > 0 {
            if mx == r { hue = (g - b) / d; if hue < 0 { hue += 6 } }
            else if mx == g { hue = (b - r) / d + 2 }
            else { hue = (r - g) / d + 4 }
            hue *= 60
        }

        // dark warm hues read as brown
        if hue >= 15, hue < 50, v < 0.62 { return .brown }
        if hue >= 50, hue < 68, v < 0.45 { return .brown }

        // pale reds/magentas read as pink
        if (hue >= 300 || hue < 15), s < 0.55, v > 0.75 { return .pink }

        switch hue {
        case ..<15: return .red
        case ..<45: return .orange
        case ..<68: return .yellow
        case ..<165: return .green
        case ..<200: return .cyan
        case ..<260: return .blue
        case ..<290: return .purple
        case ..<345: return .pink
        default: return .red
        }
    }
}
