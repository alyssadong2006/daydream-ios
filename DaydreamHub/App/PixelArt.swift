import SwiftUI

/// Tiny pixel-art sprite drawn with Canvas. Each row string maps characters to colors; "." is transparent.
struct PixelSprite: View {
    let rows: [String]
    let palette: [Character: Color]
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Canvas { ctx, size in
            let h = rows.count
            let w = rows.map(\.count).max() ?? 1
            // Snap each art pixel to whole device pixels so large sprites stay crisp without seams.
            let scale = max(displayScale, 1)
            let px = floor(min(size.width / CGFloat(w), size.height / CGFloat(h)) * scale) / scale
            guard px > 0 else { return }
            let ox = floor((size.width - px * CGFloat(w)) / 2 * scale) / scale
            let oy = floor((size.height - px * CGFloat(h)) / 2 * scale) / scale
            for (y, row) in rows.enumerated() {
                for (x, ch) in row.enumerated() {
                    guard let c = palette[ch] else { continue }
                    ctx.fill(Path(CGRect(x: ox + CGFloat(x) * px, y: oy + CGFloat(y) * px, width: px, height: px)), with: .color(c))
                }
            }
        }
        .aspectRatio(CGFloat(rows.map(\.count).max() ?? 1) / CGFloat(max(rows.count, 1)), contentMode: .fit)
        .accessibilityHidden(true)
    }
}

enum PixelArt {
    static let ink = Color(red: 0.36, green: 0.27, blue: 0.45)

    // MARK: - Grid builder

    struct Grid {
        let w: Int, h: Int
        var c: [[Character]]
        init(_ w: Int, _ h: Int) { self.w = w; self.h = h; c = Array(repeating: Array(repeating: ".", count: w), count: h) }
        mutating func set(_ x: Int, _ y: Int, _ ch: Character) { if x >= 0, y >= 0, x < w, y < h { c[y][x] = ch } }
        mutating func rect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ ch: Character) {
            for yy in y..<(y + rh) { for xx in x..<(x + rw) { set(xx, yy, ch) } }
        }
        mutating func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ ch: Character) {
            for y in 0..<h { for x in 0..<w {
                let dx = (Double(x) + 0.5 - cx) / rx, dy = (Double(y) + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1 { set(x, y, ch) }
            } }
        }
        /// Outlined ellipse with light top-left and shaded bottom-right.
        mutating func orb(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, light: Character, base: Character, shade: Character, hi: Character? = nil) {
            ellipse(cx, cy, rx + 1, ry + 1, "o")
            ellipse(cx, cy, rx, ry, shade)
            ellipse(cx - 0.6, cy - 0.6, rx - 0.9, ry - 0.9, base)
            ellipse(cx - 1.2, cy - 1.2, rx * 0.45, ry * 0.45, light)
            if let hi { set(Int(cx - rx * 0.5), Int(cy - ry * 0.5), hi) }
        }
        /// Outlined box: base fill, light top/left edge, shade bottom/right edge.
        mutating func box(_ x: Int, _ y: Int, _ bw: Int, _ bh: Int, light: Character, base: Character, shade: Character) {
            rect(x, y, bw, bh, "o")
            rect(x + 1, y + 1, bw - 2, bh - 2, base)
            rect(x + 1, y + 1, bw - 2, 1, light)
            rect(x + 1, y + 1, 1, bh - 2, light)
            rect(x + 1, y + bh - 2, bw - 2, 1, shade)
            rect(x + bw - 2, y + 1, 1, bh - 2, shade)
        }
        var rows: [String] { c.map { String($0) } }
    }

    private static func col(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }

    // MARK: - App icons (24-28px)

    static func gift() -> PixelSprite {
        var g = Grid(24, 24)
        // bow loops
        g.orb(7.5, 5.5, 4.5, 3.2, light: "L", base: "Y", shade: "y")
        g.orb(16.5, 5.5, 4.5, 3.2, light: "L", base: "Y", shade: "y")
        g.rect(5, 5, 3, 1, "o"); g.rect(16, 5, 3, 1, "o")
        // lid
        g.box(2, 9, 20, 5, light: "P", base: "B", shade: "b")
        // body
        g.box(3, 13, 18, 10, light: "P", base: "B", shade: "b")
        g.rect(4, 13, 16, 1, "o")
        g.rect(4, 14, 16, 1, "b")
        // ribbon
        g.rect(10, 9, 4, 14, "o")
        g.rect(11, 10, 2, 12, "Y"); g.rect(11, 10, 1, 12, "L"); g.rect(12, 10, 1, 12, "y")
        g.rect(10, 13, 4, 1, "o")
        // knot
        g.orb(12, 8, 2.2, 1.8, light: "L", base: "Y", shade: "y")
        // sparkles / dots
        for (x, y) in [(5, 17), (7, 20), (16, 18), (18, 21), (14, 16)] { g.set(x, y, "P") }
        g.set(1, 2, "L"); g.set(22, 2, "L"); g.set(22, 1, "L"); g.set(22, 3, "L"); g.set(21, 2, "L"); g.set(23, 2, "L")
        return PixelSprite(rows: g.rows, palette: [
            "o": ink, "P": col(1, 0.93, 0.95), "B": col(1, 0.74, 0.83), "b": col(0.90, 0.52, 0.68),
            "L": col(1, 0.97, 0.78), "Y": col(1, 0.89, 0.50), "y": col(0.90, 0.68, 0.32)])
    }

    static func music() -> PixelSprite {
        var g = Grid(24, 24)
        // beam
        for x in 9..<21 { let off = (x - 9) / 6; g.rect(x, 3 + off, 1, 5, "o") }
        for x in 10..<20 { let off = (x - 9) / 6; g.rect(x, 4 + off, 1, 3, "B"); g.set(x, 4 + off, "L"); g.set(x, 6 + off, "s") }
        // stems
        g.rect(8, 5, 3, 14, "o"); g.rect(9, 5, 1, 14, "B"); g.set(9, 8, "L"); g.rect(9, 9, 1, 10, "s")
        g.rect(18, 6, 3, 13, "o"); g.rect(19, 7, 1, 12, "B"); g.rect(19, 12, 1, 7, "s")
        // note heads
        g.orb(6.5, 19, 3.6, 2.8, light: "L", base: "B", shade: "s", hi: "W")
        g.orb(16.5, 19, 3.6, 2.8, light: "L", base: "B", shade: "s", hi: "W")
        // twinkles
        for (x, y) in [(2, 3), (3, 2), (3, 3), (3, 4), (4, 3)] { g.set(x, y, "T") }
        for (x, y) in [(22, 13), (22, 12), (22, 14)] { g.set(x, y, "T") }
        return PixelSprite(rows: g.rows, palette: [
            "o": ink, "L": col(0.93, 0.89, 1), "B": col(0.77, 0.66, 0.98), "s": col(0.56, 0.44, 0.82),
            "W": .white, "T": col(1, 0.86, 0.45)])
    }

    static func photos() -> PixelSprite {
        var g = Grid(26, 24)
        // back photo
        g.box(8, 1, 17, 16, light: "W", base: "F", shade: "f")
        g.rect(10, 3, 13, 10, "o"); g.rect(11, 4, 11, 8, "S"); g.rect(11, 4, 11, 3, "K")
        g.ellipse(18, 12, 6, 3, "g"); g.rect(11, 12, 11, 1, "o")
        g.rect(11, 11, 1, 1, "S"); g.rect(11, 12, 11, 1, "o")
        // front polaroid
        g.box(1, 6, 17, 17, light: "W", base: "F", shade: "f")
        g.rect(3, 8, 13, 10, "o"); g.rect(4, 9, 11, 8, "S"); g.rect(4, 9, 11, 3, "K")
        g.ellipse(11.5, 12.5, 2.2, 2.2, "y"); g.ellipse(11, 12, 1.2, 1.2, "Y")
        // hills
        for x in 4..<15 { for y in 14..<17 {
            let hill = Double(y) > 15.5 - 1.6 * sin(Double(x - 4) * 0.55 + 1.0)
            if hill { g.set(x, y, y == 16 ? "G" : "g") }
        } }
        // caption lines
        g.rect(5, 19, 8, 1, "k"); g.rect(5, 21, 5, 1, "k")
        return PixelSprite(rows: g.rows, palette: [
            "o": ink, "W": .white, "F": col(1, 0.98, 0.95), "f": col(0.84, 0.80, 0.90),
            "S": col(0.72, 0.90, 1), "K": col(0.86, 0.96, 1), "k": col(0.78, 0.76, 0.90),
            "g": col(0.72, 0.93, 0.78), "G": col(0.52, 0.80, 0.64),
            "y": col(1, 0.78, 0.40), "Y": col(1, 0.94, 0.62)])
    }

    static func keyboard() -> PixelSprite {
        var g = Grid(28, 22)
        g.box(0, 2, 28, 19, light: "L", base: "B", shade: "s")
        g.rect(1, 21, 26, 1, "o")
        // key rows: individual keys with light top edge and shade bottom
        func key(_ x: Int, _ y: Int, _ kw: Int) {
            g.rect(x, y, kw, 3, "k")
            g.rect(x, y, kw, 1, "W")
            g.rect(x, y + 2, kw, 1, "d")
        }
        for r in 0..<3 {
            let y = 5 + r * 4
            let n = r == 1 ? 7 : 8
            let start = r == 1 ? 4 : 3
            for i in 0..<n { key(start + i * 3, y, 2) }
        }
        key(7, 17, 14)
        key(3, 17, 3); key(22, 17, 3)
        // accent keys
        g.rect(24, 9, 2, 1, "A"); g.rect(24, 13, 2, 1, "A")
        // sparkle
        for (x, y) in [(25, 0), (25, 1), (24, 1), (26, 1), (25, 2)] { g.set(x, y, "T") }
        return PixelSprite(rows: g.rows, palette: [
            "o": ink, "L": col(0.93, 0.97, 1), "B": col(0.74, 0.85, 1), "s": col(0.55, 0.68, 0.92),
            "k": col(0.99, 0.98, 1), "W": .white, "d": col(0.78, 0.76, 0.92),
            "A": col(1, 0.62, 0.74), "T": col(1, 0.86, 0.45)])
    }

    static func palette() -> PixelSprite {
        var g = Grid(26, 22)
        g.ellipse(13, 11, 12.5, 10, "o")
        g.ellipse(13, 11, 11.5, 9, "B")
        g.ellipse(11.5, 9.5, 8, 6, "L")
        // Thumb hole.
        g.ellipse(17.5, 15.5, 2.6, 2.2, "o"); g.ellipse(17.5, 15.5, 1.6, 1.3, ".")
        // Paint dabs.
        for (x, y, c) in [(6.5, 8.5, "P"), (11.5, 5.5, "Y"), (17.5, 6.5, "M"), (6.5, 14.5, "S"), (20.5, 11.5, "V")] as [(Double, Double, Character)] {
            g.ellipse(x, y, 2.4, 2.2, "o"); g.ellipse(x, y, 1.6, 1.4, c)
        }
        g.set(6, 8, "W"); g.set(11, 5, "W"); g.set(17, 6, "W")
        // Brush.
        for i in 0..<7 { g.set(19 + i / 2, 21 - i, "K") }
        g.rect(22, 13, 2, 2, "P")
        return PixelSprite(rows: g.rows, palette: [
            "o": ink, "B": col(0.93, 0.80, 0.64), "L": col(0.98, 0.89, 0.76), "W": .white,
            "P": col(1, 0.62, 0.74), "Y": col(1, 0.86, 0.45), "M": col(0.55, 0.85, 0.72),
            "S": col(0.58, 0.78, 1), "V": col(0.76, 0.64, 0.98), "K": col(0.45, 0.32, 0.25)])
    }

    static func chest() -> PixelSprite {
        var g = Grid(26, 22)
        // Lid.
        g.ellipse(13, 8, 12.5, 6.5, "o"); g.ellipse(13, 8, 11.5, 5.5, "B"); g.ellipse(12, 6.5, 9, 3, "L")
        g.rect(0, 8, 26, 14, ".")
        g.rect(0, 8, 26, 3, "o"); g.rect(1, 9, 24, 1, "b")
        // Box.
        g.box(1, 10, 24, 12, light: "L", base: "B", shade: "b")
        // Bands and lock.
        for x in [5, 19] { g.rect(x, 2, 2, 20, "G"); g.rect(x + 1, 2, 1, 20, "g") }
        g.rect(10, 9, 6, 7, "o"); g.rect(11, 10, 4, 5, "G"); g.rect(12, 12, 2, 2, "o")
        // Sparkles.
        for (x, y) in [(1, 1), (24, 0)] { g.set(x, y, "W"); g.set(x + 1, y, "Y") }
        return PixelSprite(rows: g.rows, palette: [
            "o": ink, "B": col(0.86, 0.62, 0.45), "b": col(0.68, 0.45, 0.32), "L": col(0.95, 0.76, 0.58),
            "G": col(1, 0.84, 0.42), "g": col(0.88, 0.66, 0.28), "W": .white, "Y": col(1, 0.86, 0.45)])
    }

    static func star(_ c: Color = Color(red: 1, green: 0.86, blue: 0.40)) -> PixelSprite {
        PixelSprite(rows: [
            "...x...",
            "...x...",
            "..xxx..",
            "xxxxxxx",
            ".xxxxx.",
            ".xx.xx.",
            ".x...x."
        ], palette: ["x": c])
    }

    static func heart() -> PixelSprite {
        PixelSprite(rows: [
            ".xx.xx.",
            "xxxxxxx",
            "xxxxxxx",
            ".xxxxx.",
            "..xxx..",
            "...x..."
        ], palette: ["x": Color(red: 1, green: 0.60, blue: 0.72)])
    }

    static func cloud() -> PixelSprite {
        PixelSprite(rows: [
            "....xxx.....",
            "...xxxxx.xx.",
            ".xxxxxxxxxxx",
            "xxxxxxxxxxxx",
            ".xxxxxxxxxx."
        ], palette: ["x": Color(red: 0.66, green: 0.82, blue: 0.98)])
    }
}
