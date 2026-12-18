import SwiftUI
import UIKit
import ImageIO

/// Original pixel illustrations for the built-in theme packs, built with `PixelArt.Grid`.
/// The jade guardian is fan-made art inspired by a character's colors and silhouette, not game artwork.
enum ThemeArt {
    private static func col(_ hex: String) -> Color {
        let v = UInt32(hex, radix: 16) ?? 0
        return Color(.sRGB, red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255,
                     blue: Double(v & 255) / 255, opacity: 1)
    }

    static func sprite(_ illustration: ThemeIllustration) -> PixelSprite? {
        switch illustration {
        case .jadeCloud: return jadeCloudEmblem()
        case .starrySky: return sleepyMoon()
        case .flowerGarden: return flowerBasket()
        case .photo, .none: return nil
        }
    }

    // MARK: Jade cloud emblem (original)

    /// A round jade medallion with curling clouds, a gold moon disc and drifting sparkles.
    static func jadeCloudEmblem() -> PixelSprite {
        var g = PixelArt.Grid(48, 46)
        // Gold rim and jade face of the medallion.
        g.ellipse(24, 22, 20, 20, "o")
        g.ellipse(24, 22, 19, 19, "G")
        g.ellipse(24, 22, 17.5, 17.5, "g")
        g.ellipse(24, 22, 16.5, 16.5, "J")
        g.ellipse(21, 18, 12, 12, "L")
        g.ellipse(27, 27, 12, 11, "j")
        // Soft radial shading: lighter toward the top-left.
        for y in 0..<g.h { for x in 0..<g.w where g.c[y][x] == "J" {
            let dx = Double(x) - 18, dy = Double(y) - 14
            let d = (dx * dx + dy * dy).squareRoot()
            if d < 9 { g.set(x, y, "L") } else if d > 21 { g.set(x, y, "j") }
        } }
        // Gold moon disc with a crescent shadow.
        g.ellipse(31, 14, 5.5, 5.5, "o"); g.ellipse(31, 14, 4.6, 4.6, "Y"); g.ellipse(33, 12.5, 3.6, 3.6, "y")
        for (x, y) in [(29, 12), (30, 11)] { g.set(x, y, "W") }
        // Curling clouds: stacked arcs ending in spirals, white with mist shading.
        func cloud(_ cx: Int, _ cy: Int, _ r: Double) {
            g.ellipse(Double(cx), Double(cy), r + 1, r * 0.75 + 1, "o")
            g.ellipse(Double(cx), Double(cy), r, r * 0.75, "C")
            g.ellipse(Double(cx) + r * 0.25, Double(cy) + r * 0.3, r * 0.8, r * 0.4, "c")
            // Spiral curl.
            let curl = [(-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 0)]
            for (dx, dy) in curl { g.set(cx + dx - Int(r * 0.4), cy + dy, "m") }
        }
        cloud(15, 28, 6); cloud(26, 31, 7); cloud(36, 27, 5)
        g.rect(9, 33, 30, 2, "o"); g.rect(10, 33, 28, 1, "C"); g.rect(10, 34, 28, 1, "c")
        // Thin gold ring inside the rim.
        for y in 0..<g.h { for x in 0..<g.w {
            let dx = Double(x) + 0.5 - 24, dy = Double(y) + 0.5 - 22
            let d = (dx * dx + dy * dy).squareRoot()
            if d > 15.6 && d < 16.4 && g.c[y][x] != "o" && (x + y) % 2 == 0 { g.set(x, y, "g") }
        } }
        // Tassel hanging below.
        g.rect(23, 42, 3, 1, "o"); g.rect(24, 41, 1, 3, "G")
        for x in 22...26 { for y in 44..<46 { g.set(x, y, x == 24 ? "R" : "r") } }
        // Sparkles.
        for (x, y, big) in [(4, 6, true), (44, 5, true), (3, 34, false), (45, 36, false)] {
            g.set(x, y, "W")
            for d in 1...(big ? 2 : 1) {
                let c: Character = d == 2 ? "y" : "Y"
                g.set(x - d, y, c); g.set(x + d, y, c); g.set(x, y - d, c); g.set(x, y + d, c)
            }
        }
        return PixelSprite(rows: g.rows, palette: [
            "o": col("173F45"), "G": col("E7BE5E"), "g": col("B98A2F"), "Y": col("FFE08A"), "y": col("F2C060"),
            "J": col("5CC2AC"), "L": col("8FE0CB"), "j": col("2E7D70"), "W": col("FFFFFF"),
            "C": col("FFFFFF"), "c": col("D3EFE8"), "m": col("7FBFB2"), "R": col("D6506A"), "r": col("A83A55")])
    }

    // MARK: Sleepy moon

    static func sleepyMoon() -> PixelSprite {
        var g = PixelArt.Grid(44, 40)
        // Crescent: outlined disc with a bite taken out.
        g.ellipse(17, 18, 14, 14, "o")
        g.ellipse(17, 18, 13, 13, "Y")
        g.ellipse(15, 20, 10, 10.5, "y")
        g.ellipse(15, 15, 7, 7, "L")
        g.ellipse(25, 13, 11.5, 11.5, "o")
        g.ellipse(25.5, 12.5, 11, 11, ".")
        // Drop outline pixels the bite left floating in the sky.
        let painted = g
        for y in 0..<g.h { for x in 0..<g.w where painted.c[y][x] == "o" {
            let touches = [(-1, 0), (1, 0), (0, -1), (0, 1)].contains { dx, dy in
                let nx = x + dx, ny = y + dy
                return nx >= 0 && ny >= 0 && nx < g.w && ny < g.h && !".o".contains(painted.c[ny][nx])
            }
            if !touches { g.set(x, y, ".") }
        } }
        // Craters.
        g.ellipse(9, 24, 1.6, 1.6, "d"); g.ellipse(14, 28, 1.2, 1.2, "d")
        // Sleeping eye and rosy cheek.
        for (x, y) in [(8, 17), (9, 18), (10, 18), (11, 18), (12, 17)] { g.set(x, y, "o") }
        g.rect(7, 21, 3, 1, "B")
        g.set(13, 23, "o"); g.set(14, 24, "o")
        // Floating Z's.
        func z(_ x: Int, _ y: Int) {
            g.rect(x, y, 4, 1, "W"); g.set(x + 2, y + 1, "W"); g.set(x + 1, y + 2, "W"); g.rect(x, y + 3, 4, 1, "W")
        }
        z(27, 21); z(32, 15)
        // Stars.
        func star(_ x: Int, _ y: Int, big: Bool) {
            g.set(x, y, "W")
            for d in 1...(big ? 2 : 1) { g.set(x - d, y, "Y"); g.set(x + d, y, "Y"); g.set(x, y - d, "Y"); g.set(x, y + d, "Y") }
        }
        star(38, 5, big: true); star(31, 3, big: false); star(41, 14, big: false); star(4, 4, big: false); star(36, 28, big: true)
        // Shooting star trail.
        for i in 0..<14 {
            let x = 16 + i, y = 38 - i / 2
            g.set(x, y, i < 4 ? "p" : i < 9 ? "P" : "Y")
        }
        g.set(30, 31, "W"); g.set(30, 30, "Y"); g.set(31, 31, "Y"); g.set(29, 31, "Y"); g.set(30, 32, "Y")
        // A little cloud the moon rests on.
        g.ellipse(12, 33, 9, 3.2, "o"); g.ellipse(12, 33, 8, 2.4, "C")
        g.ellipse(8, 31, 4, 2.6, "o"); g.ellipse(8, 31, 3, 1.8, "C")
        g.ellipse(16, 31, 4.5, 3, "o"); g.ellipse(16, 31, 3.5, 2.2, "C")
        g.rect(5, 33, 14, 1, "c")
        return PixelSprite(rows: g.rows, palette: [
            "o": col("3A2F5C"), "Y": col("FFE08A"), "y": col("F4C760"), "L": col("FFF2C4"), "d": col("E2A94C"),
            "B": col("FF9EB1"), "W": col("FFFFFF"), "P": col("C9B6FF"), "p": col("8E7BDB"),
            "C": col("E9E4FF"), "c": col("C8BFF2")])
    }

    // MARK: Flower basket

    static func flowerBasket() -> PixelSprite {
        var g = PixelArt.Grid(44, 42)
        // Stems and leaves.
        for (x, top) in [(10, 12), (16, 7), (22, 11), (28, 6), (34, 12)] {
            for y in top..<28 { g.set(x, y, "G") }
        }
        for (x, y, dir) in [(11, 19, 1), (15, 16, -1), (23, 18, 1), (27, 15, -1), (33, 20, -1)] {
            g.ellipse(Double(x + dir * 2) + 0.5, Double(y) + 0.5, 2.5, 1.3, "g")
            g.set(x + dir, y, "G")
        }
        // Tulips.
        func tulip(_ cx: Int, _ cy: Int, _ base: Character, _ shade: Character) {
            g.ellipse(Double(cx) + 0.5, Double(cy) + 0.5, 3.6, 4, "o")
            g.ellipse(Double(cx) + 0.5, Double(cy) + 0.5, 2.6, 3, base)
            g.rect(cx - 2, cy - 4, 1, 2, "o"); g.rect(cx + 2, cy - 4, 1, 2, "o"); g.rect(cx, cy - 4, 1, 2, "o")
            g.set(cx - 1, cy - 2, base); g.set(cx + 1, cy - 2, base)
            g.rect(cx + 1, cy - 1, 2, 3, shade)
            g.set(cx - 1, cy - 1, "W")
        }
        tulip(16, 7, "P", "p"); tulip(28, 6, "V", "v"); tulip(34, 12, "P", "p")
        // Daisies.
        func daisy(_ cx: Int, _ cy: Int) {
            for (dx, dy) in [(0, -3), (0, 3), (-3, 0), (3, 0), (-2, -2), (2, -2), (-2, 2), (2, 2)] {
                g.ellipse(Double(cx + dx) + 0.5, Double(cy + dy) + 0.5, 1.5, 1.5, "W")
            }
            g.ellipse(Double(cx) + 0.5, Double(cy) + 0.5, 1.8, 1.8, "Y")
            g.set(cx + 1, cy + 1, "y")
        }
        daisy(10, 12); daisy(22, 11)
        // Tiny blossoms.
        for (x, y) in [(6, 20), (38, 18), (19, 17)] {
            g.set(x, y, "y"); g.set(x - 1, y, "P"); g.set(x + 1, y, "P"); g.set(x, y - 1, "P"); g.set(x, y + 1, "P")
        }
        // Woven basket.
        g.rect(4, 26, 36, 3, "o"); g.rect(5, 27, 34, 1, "N")
        for y in 29..<40 {
            let inset = (y - 29) / 3
            g.rect(5 + inset, y, 34 - inset * 2, 1, "o")
            g.rect(6 + inset, y, 32 - inset * 2, 1, (y % 3 == 0) ? "n" : "N")
            for x in stride(from: 8 + inset + (y % 2), to: 37 - inset, by: 4) { g.set(x, y, "n") }
        }
        g.rect(8, 40, 28, 1, "o")
        // Ribbon bow.
        g.ellipse(18.5, 29.5, 2.4, 1.6, "R"); g.ellipse(25.5, 29.5, 2.4, 1.6, "R")
        g.rect(21, 28, 2, 3, "r")
        g.set(20, 32, "R"); g.set(19, 33, "R"); g.set(23, 32, "R"); g.set(24, 33, "R")
        // Drifting petals.
        for (x, y) in [(2, 5), (40, 3), (41, 28), (1, 34)] { g.rect(x, y, 2, 1, "P"); g.set(x + 1, y + 1, "p") }
        return PixelSprite(rows: g.rows, palette: [
            "o": col("5B3550"), "G": col("5DA36A"), "g": col("8FD49A"),
            "P": col("FF9DBB"), "p": col("E16D94"), "V": col("C7A3FF"), "v": col("9A72E0"),
            "W": col("FFFFFF"), "Y": col("FFD45E"), "y": col("F2A93B"),
            "N": col("E9B98A"), "n": col("C98E5E"), "R": col("FF7FA3"), "r": col("D9507A")])
    }
}

// MARK: - Motif backdrops

extension Color {
    /// 6-digit RGB hex without "#"; falls back when invalid.
    init(themeHex: String, fallback: Color = .white) {
        guard ThemePack.isHex(themeHex), let v = UInt32(themeHex, radix: 16) else { self = fallback; return }
        self.init(.sRGB, red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255,
                  blue: Double(v & 255) / 255, opacity: 1)
    }
}

/// Draws the theme-pack-specific motifs (jade clouds, starfield, petals). Other motifs are drawn by callers.
enum ThemeMotifPainter {
    static func paint(_ motif: ThemeMotif, in context: GraphicsContext, size: CGSize, accent: Color, light: Color = .white) {
        func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
            context.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c))
        }
        func hash(_ a: Int, _ b: Int) -> Int { abs((a &* 73856093) ^ (b &* 19349663)) % 97 }
        switch motif {
        case .starfield:
            let step: CGFloat = 13
            for y in 0..<Int(size.height / step) + 1 {
                for x in 0..<Int(size.width / step) + 1 {
                    let h = hash(x, y)
                    let ox = CGFloat(x) * step + CGFloat(h % 9), oy = CGFloat(y) * step + CGFloat((h / 9) % 9)
                    if h < 9 {
                        px(ox, oy, 2, 2, light.opacity(0.85))
                    } else if h < 12 {
                        px(ox + 2, oy, 2, 6, accent.opacity(0.75)); px(ox, oy + 2, 6, 2, accent.opacity(0.75))
                        px(ox + 2, oy + 2, 2, 2, light)
                    } else if h < 20 {
                        px(ox, oy, 1, 1, light.opacity(0.5))
                    }
                }
            }
            // Shooting star across the top-right.
            for i in 0..<10 {
                px(size.width - 18 - CGFloat(i) * 3, 8 + CGFloat(i) * 1.5, 3, 2, accent.opacity(0.7 - Double(i) * 0.06))
            }
        case .petals:
            let step: CGFloat = 19
            for y in 0..<Int(size.height / step) + 1 {
                for x in 0..<Int(size.width / step) + 1 where hash(x, y) % 3 == 0 {
                    let ox = CGFloat(x) * step + CGFloat(hash(y, x) % 10), oy = CGFloat(y) * step + CGFloat(hash(x, x + y) % 8)
                    let c = accent.opacity(hash(x + 1, y) % 2 == 0 ? 0.30 : 0.18)
                    px(ox, oy, 4, 2, c); px(ox + 2, oy + 2, 3, 2, c)
                }
            }
            // Daisy chain along the bottom edge.
            for x in stride(from: CGFloat(9), to: size.width, by: 24) {
                let y = size.height - 9
                for (dx, dy) in [(0, -3), (0, 3), (-3, 0), (3, 0)] as [(CGFloat, CGFloat)] {
                    px(x + dx, y + dy, 3, 3, light.opacity(0.85))
                }
                px(x, y, 3, 3, Color(red: 1, green: 0.83, blue: 0.37).opacity(0.9))
            }
        case .jadeClouds:
            // Stylized Xianzhou-like curling clouds: stepped pixel arcs.
            let spots: [(CGFloat, CGFloat, CGFloat)] = [(0.12, 0.18, 1), (0.78, 0.12, 0.8), (0.55, 0.62, 1.1),
                                                       (0.08, 0.80, 0.9), (0.90, 0.78, 1)]
            for (fx, fy, k) in spots {
                let cx = fx * size.width, cy = fy * size.height, s = 3 * k
                let c = accent.opacity(0.20)
                // Spiral: three stacked arcs ending in a curl.
                px(cx - 6 * s, cy, 12 * s, s, c)
                px(cx - 4 * s, cy - s, 3 * s, s, c)
                px(cx + 1 * s, cy - 2 * s, 4 * s, s, c)
                px(cx + 5 * s, cy - s, s, s, c)
                px(cx + 2 * s, cy - s, s, s, c)
                px(cx - 7 * s, cy + s, 2 * s, s, c)
                px(cx - 8 * s, cy, s, s, c)
                px(cx - 3 * s, cy + s, 8 * s, s, light.opacity(0.35))
            }
            // Fine gold pinstripes at the top and bottom.
            px(0, 3, size.width, 1, Color(red: 0.90, green: 0.75, blue: 0.37).opacity(0.45))
            px(0, size.height - 4, size.width, 1, Color(red: 0.90, green: 0.75, blue: 0.37).opacity(0.45))
        case .stars, .checker, .confetti, .plain:
            break
        }
    }
}

/// Loads a theme pack's own photo, downsampled for widget memory limits.
enum ThemePhotoLoader {
    static func load(id: String, pixel: Bool = false, maxPixels: CGFloat = 700) -> UIImage? {
        guard let url = ThemePackStore.photoURL(for: id, pixel: pixel),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber, size.intValue > 0, size.intValue <= 6_000_000,
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Shows a pack's illustration: pixel art, its own photo, or nothing.
struct ThemeIllustrationView: View {
    let pack: ThemePack
    var photo: UIImage? = nil

    var body: some View {
        let pixel = pack.pixelate == true
        if pack.illustration == .photo, let image = photo ?? ThemePhotoLoader.load(id: pack.id, pixel: pixel) {
            // Pixel versions are tiny on purpose; nearest-neighbor keeps the pixels crisp.
            Image(uiImage: image).interpolation(pixel ? .none : .high).resizable().scaledToFill()
        } else if let sprite = ThemeArt.sprite(pack.illustration) {
            sprite
        }
    }
}
