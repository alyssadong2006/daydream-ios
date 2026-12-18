import UIKit

/// Theme-pack backdrops. Deterministic so the pattern doesn't jump between redraws.
enum KeyboardMotif {
    private static func hash(_ a: Int, _ b: Int) -> Int { abs((a &* 73856093) ^ (b &* 19349663)) % 97 }

    static func draw(_ pattern: String, in ctx: CGContext, bounds: CGRect, accent: UIColor) {
        func fill(_ r: CGRect, _ c: UIColor) { ctx.setFillColor(c.cgColor); ctx.fill(r) }
        switch pattern {
        case "stars":
            let step: CGFloat = 15
            for y in 0..<Int(bounds.height / step) + 1 {
                for x in 0..<Int(bounds.width / step) + 1 {
                    let h = hash(x, y)
                    let ox = CGFloat(x) * step + CGFloat(h % 10), oy = CGFloat(y) * step + CGFloat((h / 10) % 9)
                    if h < 8 {
                        fill(CGRect(x: ox, y: oy, width: 2, height: 2), accent.withAlphaComponent(0.55))
                    } else if h < 11 {
                        let c = UIColor(red: 1, green: 0.86, blue: 0.45, alpha: 0.7)
                        fill(CGRect(x: ox + 2, y: oy, width: 2, height: 6), c)
                        fill(CGRect(x: ox, y: oy + 2, width: 6, height: 2), c)
                    } else if h < 18 {
                        fill(CGRect(x: ox, y: oy, width: 1, height: 1), accent.withAlphaComponent(0.35))
                    }
                }
            }
        case "petals":
            let step: CGFloat = 20
            for y in 0..<Int(bounds.height / step) + 1 {
                for x in 0..<Int(bounds.width / step) + 1 where hash(x, y) % 3 == 0 {
                    let ox = CGFloat(x) * step + CGFloat(hash(y, x) % 10), oy = CGFloat(y) * step + CGFloat(hash(x, x + y) % 8)
                    let c = UIColor(red: 1, green: 0.55, blue: 0.70, alpha: hash(x + 1, y) % 2 == 0 ? 0.30 : 0.18)
                    fill(CGRect(x: ox, y: oy, width: 5, height: 2), c)
                    fill(CGRect(x: ox + 2, y: oy + 2, width: 4, height: 2), c)
                }
            }
        case "clouds":
            let c = accent.withAlphaComponent(0.13)
            let spots: [(CGFloat, CGFloat)] = [(0.1, 0.2), (0.45, 0.08), (0.8, 0.3), (0.25, 0.65), (0.65, 0.75), (0.95, 0.9)]
            for (fx, fy) in spots {
                let cx = fx * bounds.width, cy = fy * bounds.height, s: CGFloat = 4
                fill(CGRect(x: cx - 6 * s, y: cy, width: 12 * s, height: s), c)
                fill(CGRect(x: cx - 4 * s, y: cy - s, width: 3 * s, height: s), c)
                fill(CGRect(x: cx + s, y: cy - 2 * s, width: 4 * s, height: s), c)
                fill(CGRect(x: cx + 5 * s, y: cy - s, width: s, height: s), c)
                fill(CGRect(x: cx - 7 * s, y: cy + s, width: 2 * s, height: s), c)
            }
            let gold = UIColor(red: 0.90, green: 0.75, blue: 0.37, alpha: 0.35)
            fill(CGRect(x: 0, y: 2, width: bounds.width, height: 1), gold)
        default: break
        }
    }
}
