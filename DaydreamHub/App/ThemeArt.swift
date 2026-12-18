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
        case .jadeGuardian: return jadeGuardian()
        case .starrySky: return sleepyMoon()
        case .flowerGarden: return flowerBasket()
        case .photo, .none: return nil
        }
    }

    // MARK: Jade Cloud Guardian (chibi, fan-made)

    static func jadeGuardian() -> PixelSprite {
        var g = PixelArt.Grid(44, 46)
        // Spear behind the figure: shaft, jade tassel and silver tip.
        for y in 7..<45 { g.set(37, y, "o"); g.set(38, y, "K"); g.set(39, y, "o") }
        for y in 0..<7 {
            let half = y / 2
            g.rect(38 - half - 1, y, half * 2 + 3, 1, "o")
            if half > 0 { g.rect(38 - half, y, half * 2 + 1, 1, "T") }
        }
        g.set(38, 1, "t"); g.set(38, 2, "t")
        g.rect(35, 7, 7, 2, "G")
        g.rect(36, 9, 2, 6, "J"); g.rect(39, 9, 2, 5, "j"); g.rect(36, 14, 2, 1, "j")

        // Long dark hair behind the head and a low tail.
        g.ellipse(21, 14, 13.5, 12, "o")
        g.ellipse(21, 14, 12.5, 11, "H")
        g.rect(8, 14, 4, 14, "o"); g.rect(9, 14, 3, 13, "H")
        g.rect(31, 14, 4, 16, "o"); g.rect(31, 14, 3, 15, "H")
        g.rect(32, 24, 3, 10, "o"); g.rect(32, 24, 2, 9, "H")
        // Face.
        g.ellipse(21, 18, 10, 8.4, "o")
        g.ellipse(21, 18, 9, 7.5, "S")
        for x in 14...28 { g.set(x, 25, "s") }
        // Fringe: uneven pointed bangs over the forehead.
        let fringe = [4, 6, 5, 7, 4, 6, 8, 5, 6, 4, 7, 5, 6, 4, 5, 3, 4]
        for (i, len) in fringe.enumerated() {
            let x = 12 + i
            g.rect(x, 8, 1, len + 2, "H")
        }
        for x in [15, 19, 23, 27] { g.set(x, 9, "h"); g.set(x, 10, "h") }
        // Soft shine across the crown.
        for (x, y) in [(15, 5), (16, 4), (17, 4), (18, 4), (24, 4), (25, 5)] { g.set(x, y, "h") }
        // Eyes: teal with dark lid and a sparkle.
        for ex in [15, 25] {
            g.rect(ex, 17, 3, 1, "o")
            g.rect(ex, 18, 3, 3, "E")
            g.rect(ex, 18, 3, 1, "e")
            g.set(ex, 19, "W")
            g.set(ex + 2, 20, "e")
        }
        // Red eyeliner flick, blush and a calm mouth.
        g.set(18, 18, "R"); g.set(24, 18, "R")
        g.rect(13, 22, 2, 1, "B"); g.rect(28, 22, 2, 1, "B")
        g.rect(20, 23, 3, 1, "m")

        // Coat body widening downward.
        for y in 27..<44 {
            let half = 6 + (y - 27) / 2
            g.rect(21 - half - 1, y, half * 2 + 3, 1, "o")
            g.rect(21 - half, y, half * 2 + 1, 1, "W")
            g.set(21 + half, y, "w")
        }
        g.rect(19, 26, 5, 2, "s")
        // Dark inner layer and jade collar.
        for y in 27..<33 {
            let spread = (y - 27) / 2
            g.rect(20 - spread, y, spread * 2 + 3, 1, "D")
            g.set(19 - spread, y, "J"); g.set(23 + spread, y, "J")
        }
        // Sash, buckle and coat trim.
        g.rect(11, 35, 21, 2, "j"); g.rect(11, 35, 21, 1, "J")
        g.rect(20, 34, 3, 4, "G")
        for y in 37..<44 { g.set(21, y, "w") }
        g.rect(8, 43, 27, 1, "J")
        // Sleeves with hands reaching to the spear.
        g.ellipse(11, 33, 3.5, 4, "o"); g.ellipse(11, 33, 2.5, 3, "W")
        g.ellipse(33, 31, 3.5, 3.5, "o"); g.ellipse(33, 31, 2.5, 2.5, "W")
        g.rect(35, 30, 3, 3, "S"); g.set(36, 30, "o")

        // Jade clouds at the feet and gold sparkles.
        for (cx, cy) in [(5.0, 40.0), (40.0, 41.0)] {
            g.ellipse(cx, cy, 5, 2.6, "c"); g.ellipse(cx - 1.5, cy - 1.5, 3, 2, "C")
        }
        for (x, y) in [(3, 6), (5, 3), (30, 2)] {
            g.set(x, y, "G"); g.set(x - 1, y, "g"); g.set(x + 1, y, "g"); g.set(x, y - 1, "g"); g.set(x, y + 1, "g")
        }
        return PixelSprite(rows: g.rows, palette: [
            "o": col("16262D"), "H": col("20242E"), "h": col("3C4757"),
            "S": col("FDE6D8"), "s": col("F0C3B2"), "E": col("3DB8A8"), "e": col("1B5F5E"),
            "W": col("F7FAF8"), "w": col("C7D9D5"), "D": col("26313A"),
            "J": col("5CC2AC"), "j": col("2E7D70"), "G": col("E7BE5E"), "g": col("F6E2A1"),
            "B": col("F6A8B5"), "R": col("D6506A"), "m": col("B3685E"),
            "K": col("6B4A38"), "T": col("D3DEE5"), "t": col("FFFFFF"),
            "C": col("FFFFFF"), "c": col("BFE7DD")])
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
    static func load(id: String, maxPixels: CGFloat = 700) -> UIImage? {
        guard let url = ThemePackStore.photoURL(for: id),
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
        if pack.illustration == .photo, let image = photo ?? ThemePhotoLoader.load(id: pack.id) {
            Image(uiImage: image).resizable().scaledToFill()
        } else if let sprite = ThemeArt.sprite(pack.illustration) {
            sprite
        }
    }
}
