import SwiftUI

/// Reusable full-viewport pixel-art scene: layered pastel sky with tiled diamond pattern,
/// stars, clouds, a rooftop skyline, hills, trees, flowers and hearts along the bottom.
/// Usage: `.background { PixelWallpaper() }`
struct PixelWallpaper: View {
    init() {}

    private static let cols = 56
    private static let sceneRows = 32

    var body: some View {
        Canvas { ctx, size in
            let px = size.width / CGFloat(Self.cols)
            let w = Self.cols
            let h = Int(ceil(size.height / px))
            func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
            func cell(_ x: Int, _ y: Int, _ c: Color, _ n: Int = 1) {
                let x0 = floor(CGFloat(x) * px), x1 = ceil(CGFloat(x + n) * px)
                let y0 = floor(CGFloat(y) * px), y1 = ceil(CGFloat(y + 1) * px)
                ctx.fill(Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)), with: .color(c))
            }
            func hash(_ a: Int, _ b: Int) -> Int { abs((a &* 73856093) ^ (b &* 19349663) ^ 0x5bd1e995) % 1000 }
            func sprite(_ rows: [String], _ x0: Int, _ y0: Int, _ pal: [Character: Color]) {
                for (j, r) in rows.enumerated() { for (i, ch) in r.enumerated() { if let c = pal[ch] { cell(x0 + i, y0 + j, c) } } }
            }

            let horizon = h - Self.sceneRows

            // MARK: Sky (banded with dithered seams)
            let bands: [Color] = [rgb(0.90, 0.88, 1.0), rgb(0.94, 0.90, 1.0), rgb(0.98, 0.92, 0.98), rgb(1.0, 0.93, 0.95), rgb(1.0, 0.94, 0.88)]
            let bandH = max(1, h / bands.count)
            for y in 0..<h {
                let i = min(bands.count - 1, y / bandH)
                let edge = y - i * bandH
                var c = bands[i]
                if i > 0 && edge < 3 {
                    // dither into previous band
                    let prev = bands[i - 1]
                    for x in 0..<w {
                        let useprev = edge == 0 ? (x + y) % 2 == 0 : (edge == 1 ? (x % 2 == 0 && y % 2 == 0) : false)
                        cell(x, y, useprev ? prev : c)
                    }
                    continue
                }
                c = bands[i]
                cell(0, y, c, w)
            }

            // MARK: Tiled diamond pattern (subtle)
            let tile = 8
            let diamond: [(Int, Int)] = [(0, -1), (-1, 0), (0, 0), (1, 0), (0, 1)]
            let tileColor = Color.white.opacity(0.45)
            var ty = 2
            var row = 0
            while ty < horizon {
                var tx = row % 2 == 0 ? 2 : 2 + tile / 2
                while tx < w + tile {
                    for (dx, dy) in diamond { cell(tx + dx, ty + dy, tileColor) }
                    tx += tile
                }
                ty += tile / 2; row += 1
            }

            // MARK: Stars
            let starCols: [Color] = [rgb(1, 0.86, 0.42), rgb(1, 0.72, 0.84), rgb(0.72, 0.62, 1), .white]
            for n in 0..<46 {
                let sx = hash(n, 1) * w / 1000
                let sy = hash(n, 2) * max(1, horizon - 6) / 1000
                let c = starCols[n % starCols.count]
                if n % 3 == 0 {
                    cell(sx, sy, c); cell(sx - 1, sy, c.opacity(0.8)); cell(sx + 1, sy, c.opacity(0.8)); cell(sx, sy - 1, c.opacity(0.8)); cell(sx, sy + 1, c.opacity(0.8))
                } else {
                    cell(sx, sy, c.opacity(0.9))
                }
            }

            // MARK: Clouds (two-tone, pixel)
            let cloudA = [
                "......xxxx..........",
                "....xxxxxxxx...xxx..",
                "..xxxxxxxxxxxxxxxxxx",
                ".xxxxxxxxxxxxxxxxxxx",
                "xxxxxxxxxxxxxxxxxxxx",
                "sssssssssssssssssss."
            ]
            let cloudB = [
                "....xxx.......",
                "..xxxxxxx.xx..",
                ".xxxxxxxxxxxx.",
                "xxxxxxxxxxxxxx",
                "ssssssssssssss"
            ]
            let cp: [Character: Color] = ["x": .white, "s": rgb(0.84, 0.88, 1)]
            sprite(cloudA, 2, max(3, horizon / 5), cp)
            sprite(cloudB, w - 17, max(1, horizon / 12), cp)
            sprite(cloudB, w / 2 - 6, max(6, horizon / 2 - 4), cp)
            sprite(cloudA, w - 22, max(9, horizon * 2 / 3 - 8), cp)
            sprite(cloudB, 3, max(14, horizon * 3 / 4), cp)

            // MARK: Skyline / rooftops
            let wall = rgb(0.84, 0.84, 0.97), wallShade = rgb(0.76, 0.77, 0.93)
            let roof = rgb(1, 0.72, 0.82), roofDark = rgb(0.92, 0.58, 0.72)
            let win = rgb(1, 0.92, 0.62)
            var bx = -2
            var bi = 0
            while bx < w {
                let bw = 6 + hash(bi, 7) % 4
                let bh = 8 + hash(bi, 8) % 10
                let top = h - 8 - bh
                for y in top..<h { cell(bx, y, wall, bw); cell(bx + bw - 1, y, wallShade) }
                if bi % 2 == 0 {
                    // pitched roof
                    for r in 0..<4 {
                        let rx = bx - 1 + r, rw = bw + 2 - r * 2
                        if rw > 0 { cell(rx, top - 1 - r, r == 0 ? roofDark : roof, rw) }
                    }
                } else {
                    cell(bx - 1, top - 1, roofDark, bw + 2); cell(bx - 1, top - 2, roof, bw + 2)
                    cell(bx + 1, top - 4, wallShade); cell(bx + 1, top - 3, wallShade) // chimney
                }
                var wy = top + 2
                while wy < h - 10 {
                    var wx = bx + 1
                    while wx < bx + bw - 2 { cell(wx, wy, win); cell(wx, wy + 1, win); wx += 3 }
                    wy += 4
                }
                bx += bw + 1 + hash(bi, 9) % 2; bi += 1
            }

            // MARK: Far hills
            let farHill = rgb(0.78, 0.92, 0.88), farHillDark = rgb(0.70, 0.86, 0.82)
            for x in 0..<w {
                let t = Double(x)
                let top = h - 14 + Int(round(2.5 * sin(t * 0.16 + 0.8)))
                cell(x, top, farHillDark)
                for y in (top + 1)..<h { cell(x, y, farHill) }
            }

            // MARK: Trees
            func tree(_ cx: Int, _ baseY: Int, _ r: Int, _ canopy: Color, _ light: Color, _ shade: Color) {
                let trunk = rgb(0.72, 0.52, 0.48)
                for y in (baseY - r - 1)..<baseY { cell(cx, y, trunk); cell(cx + 1, y, rgb(0.60, 0.42, 0.42)) }
                let cy = baseY - r * 2 + 1
                for dy in -r...r { for dx in -r...r {
                    let d = Double(dx * dx) / Double(r * r) * 0.85 + Double(dy * dy) / Double(r * r)
                    if d <= 1.0 {
                        let isLight = dx + dy < -r / 2
                        let isShade = dx + dy > r / 2
                        cell(cx + dx, cy + dy, isLight ? light : (isShade ? shade : canopy))
                    }
                } }
            }
            let treeSpots: [(Int, Int, Int)] = [(5, 4, 0), (17, 5, 1), (31, 4, 0), (43, 5, 1), (52, 4, 0)]
            for (tx, r, kind) in treeSpots {
                let baseY = h - 10 + Int(round(1.5 * sin(Double(tx) * 0.2)))
                if kind == 1 {
                    tree(tx, baseY, r, rgb(1, 0.78, 0.86), rgb(1, 0.90, 0.94), rgb(0.95, 0.62, 0.76))
                } else {
                    tree(tx, baseY, r, rgb(0.55, 0.82, 0.66), rgb(0.72, 0.92, 0.78), rgb(0.40, 0.68, 0.55))
                }
            }

            // MARK: Near hill with grass and flowers
            let grass = rgb(0.62, 0.86, 0.70), grassDark = rgb(0.46, 0.74, 0.60), grassTop = rgb(0.74, 0.92, 0.76)
            let soil = rgb(0.52, 0.78, 0.62)
            func nearTop(_ x: Int) -> Int { h - 7 + Int(round(1.4 * sin(Double(x) * 0.13 + 4.0))) }
            for x in 0..<w {
                let top = nearTop(x)
                cell(x, top, grassTop)
                cell(x, top + 1, grass)
                for y in (top + 2)..<h { cell(x, y, (x + y) % 5 == 0 ? soil : grass) }
                if hash(x, 3) % 3 == 0 { cell(x, top - 1, grassDark) } // blades
            }
            // foreground strip
            for x in 0..<w {
                cell(x, h - 2, grassDark); cell(x, h - 1, grassDark)
                if x % 4 == 1 { cell(x, h - 3, grassDark) }
            }
            // fence
            let fence = rgb(1, 0.97, 0.96)
            var fx = 9
            while fx < 22 {
                let top = nearTop(fx) - 1
                cell(fx, top - 1, fence); cell(fx, top, fence); cell(fx, top + 1, rgb(0.90, 0.86, 0.95))
                if fx + 4 < 22 { cell(fx + 1, top, fence, 3) }
                fx += 4
            }
            // flowers & hearts
            let petals: [Color] = [rgb(1, 0.62, 0.76), rgb(1, 0.86, 0.45), rgb(0.78, 0.66, 1), .white, rgb(0.62, 0.80, 1)]
            let stem = rgb(0.34, 0.62, 0.48)
            var x = 2, i = 0
            while x < w - 1 {
                let top = nearTop(x) + 3 + (i % 3)
                if top < h - 3 {
                    if i % 6 == 5 {
                        sprite([".x.x.", "xxxxx", ".xxx.", "..x.."], x - 2, top - 3, ["x": rgb(1, 0.55, 0.70)])
                    } else {
                        let p = petals[i % petals.count]
                        cell(x, top, stem); cell(x, top + 1, stem)
                        cell(x, top - 2, p); cell(x - 1, top - 1, p); cell(x + 1, top - 1, p); cell(x, top, p)
                        cell(x, top - 1, rgb(1, 0.95, 0.6))
                        cell(x, top, stem)
                    }
                }
                x += 3 + hash(i, 5) % 3; i += 1
            }
            // butterflies
            sprite(["x.x", ".y.", "x.x"], w - 14, horizon + 8, ["x": rgb(1, 0.62, 0.76), "y": rgb(0.45, 0.35, 0.60)])
            sprite(["x.x", ".y.", "x.x"], 24, horizon + 3, ["x": rgb(0.62, 0.80, 1), "y": rgb(0.45, 0.35, 0.60)])
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
