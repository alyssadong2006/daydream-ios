import CoreGraphics
import ImageIO
import UIKit

/// Turns a picture the user chose into chunky pixel art that matches a theme pack:
/// crop to a square (biased toward the top, where faces usually are), downscale to a small grid,
/// reduce to a limited palette, nudge colors toward the pack, and darken strong edges as outlines.
/// Runs entirely on the device.
enum ThemePixelizer {
    static let gridSize = 64
    static let paletteSize = 24

    struct RGB: Equatable { var r: Double, g: Double, b: Double }

    static func rgb(hex: String) -> RGB {
        let v = UInt32(hex, radix: 16) ?? 0
        return RGB(r: Double((v >> 16) & 255), g: Double((v >> 8) & 255), b: Double(v & 255))
    }

    /// Returns PNG data of a `gridSize`×`gridSize` image, or throws if the picture can't be read.
    static func pixelate(_ data: Data, pack: ThemePack) throws -> Data {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let full = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1024
              ] as CFDictionary) else { throw ThemePackManager.ThemePackError.unreadablePhoto }
        var pixels = downscale(full).map(enhance)
        let accents = [pack.widgetBackground, pack.widgetTile, pack.widgetInk, pack.widgetBorder,
                       pack.keyboardBackground, pack.keyboardKey].map(rgb(hex:))
        let palette = kMeans(pixels, k: paletteSize, iterations: 8).map { pull($0, toward: accents, amount: 0.08) }
        pixels = pixels.map { nearest($0, in: palette) }
        pixels = outline(pixels, ink: rgb(hex: pack.widgetInk))
        return try encodePNG(pixels)
    }

    // MARK: Steps

    /// Square crop centered horizontally and 12% from the top for portraits, then area-averaged downscale.
    static func downscale(_ image: CGImage) -> [RGB] {
        let w = image.width, h = image.height, side = min(w, h)
        let x0 = (w - side) / 2
        let y0 = h > w ? Int(Double(h - side) * 0.12) : (h - side) / 2
        let n = gridSize
        // Draw the crop at 4× the grid, then average 4×4 blocks for a clean downscale.
        let big = n * 4
        var buffer = [UInt8](repeating: 0, count: big * big * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        buffer.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: big, height: big, bitsPerComponent: 8,
                                      bytesPerRow: big * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.interpolationQuality = .high
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: big, height: big))
            if let crop = image.cropping(to: CGRect(x: x0, y: y0, width: side, height: side)) {
                ctx.draw(crop, in: CGRect(x: 0, y: 0, width: big, height: big))
            }
        }
        var out = [RGB](repeating: RGB(r: 0, g: 0, b: 0), count: n * n)
        for y in 0..<n { for x in 0..<n {
            var r = 0.0, g = 0.0, b = 0.0
            for dy in 0..<4 { for dx in 0..<4 {
                let i = ((y * 4 + dy) * big + (x * 4 + dx)) * 4
                r += Double(buffer[i]); g += Double(buffer[i + 1]); b += Double(buffer[i + 2])
            } }
            out[y * n + x] = RGB(r: r / 16, g: g / 16, b: b / 16)
        } }
        return out
    }

    /// Boosts contrast and saturation so faces and edges survive the small grid.
    static func enhance(_ c: RGB) -> RGB {
        let l = 0.30 * c.r + 0.59 * c.g + 0.11 * c.b
        func adjust(_ v: Double) -> Double {
            let saturated = l + (v - l) * 1.3
            return max(0, min(255, (saturated - 128) * 1.18 + 128))
        }
        return RGB(r: adjust(c.r), g: adjust(c.g), b: adjust(c.b))
    }

    private static func distance(_ a: RGB, _ b: RGB) -> Double {
        // Weighted for perceived brightness.
        let dr = a.r - b.r, dg = a.g - b.g, db = a.b - b.b
        return 0.30 * dr * dr + 0.59 * dg * dg + 0.11 * db * db
    }

    static func nearest(_ c: RGB, in palette: [RGB]) -> RGB {
        palette.min { distance(c, $0) < distance(c, $1) } ?? c
    }

    /// Deterministic k-means (seeds spread across the brightness range) so results don't flicker.
    static func kMeans(_ pixels: [RGB], k: Int, iterations: Int) -> [RGB] {
        guard !pixels.isEmpty else { return [] }
        let sorted = pixels.sorted { ($0.r + $0.g + $0.b) < ($1.r + $1.g + $1.b) }
        var centers = (0..<k).map { sorted[min(sorted.count - 1, ($0 * sorted.count) / k + sorted.count / (2 * k))] }
        for _ in 0..<iterations {
            var sums = [RGB](repeating: RGB(r: 0, g: 0, b: 0), count: k)
            var counts = [Int](repeating: 0, count: k)
            for p in pixels {
                var best = 0, bestD = Double.infinity
                for (i, c) in centers.enumerated() {
                    let d = distance(p, c)
                    if d < bestD { bestD = d; best = i }
                }
                sums[best].r += p.r; sums[best].g += p.g; sums[best].b += p.b; counts[best] += 1
            }
            for i in 0..<k where counts[i] > 0 {
                centers[i] = RGB(r: sums[i].r / Double(counts[i]), g: sums[i].g / Double(counts[i]), b: sums[i].b / Double(counts[i]))
            }
        }
        return centers
    }

    /// Moves a color part of the way toward the closest pack accent, keeping the picture recognizable.
    static func pull(_ c: RGB, toward accents: [RGB], amount: Double) -> RGB {
        guard let target = accents.min(by: { distance(c, $0) < distance(c, $1) }) else { return c }
        return RGB(r: c.r + (target.r - c.r) * amount, g: c.g + (target.g - c.g) * amount, b: c.b + (target.b - c.b) * amount)
    }

    /// Darkens the darker side of strong brightness edges, like the hand-drawn outlines in the other packs.
    static func outline(_ pixels: [RGB], ink: RGB) -> [RGB] {
        let n = gridSize
        func lum(_ c: RGB) -> Double { 0.30 * c.r + 0.59 * c.g + 0.11 * c.b }
        var out = pixels
        for y in 0..<n { for x in 0..<n {
            let c = pixels[y * n + x], l = lum(c)
            var edge = false
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < n, ny < n else { continue }
                if lum(pixels[ny * n + nx]) - l > 55 { edge = true }
            }
            if edge {
                out[y * n + x] = RGB(r: c.r * 0.35 + ink.r * 0.3, g: c.g * 0.35 + ink.g * 0.3,
                                     b: c.b * 0.35 + ink.b * 0.3)
            }
        } }
        return out
    }

    static func encodePNG(_ pixels: [RGB]) throws -> Data {
        let n = gridSize
        var bytes = [UInt8](repeating: 255, count: n * n * 4)
        for (i, p) in pixels.enumerated() {
            bytes[i * 4] = UInt8(max(0, min(255, p.r.rounded())))
            bytes[i * 4 + 1] = UInt8(max(0, min(255, p.g.rounded())))
            bytes[i * 4 + 2] = UInt8(max(0, min(255, p.b.rounded())))
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let png = UIImage(cgImage: cg).pngData() else { throw ThemePackManager.ThemePackError.unreadablePhoto }
        return png
    }
}
