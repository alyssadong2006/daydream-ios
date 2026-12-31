import SwiftUI

/// Decorative pixels stay behind the widget's links. WidgetKit still owns the outer mask.
struct WidgetBackdrop: View {
    let background: Color
    let accent: Color
    let pattern: LauncherPattern

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(background))
            guard pattern != .plain else { return }
            if let motif = ThemeMotif(rawValue: pattern.rawValue), [.jadeClouds, .starfield, .petals].contains(motif) {
                ThemeMotifPainter.paint(motif, in: context, size: size, accent: accent)
                return
            }
            let step: CGFloat = 17
            let columns = Int(size.width / step) + 2
            let rows = Int(size.height / step) + 2
            for y in 0..<rows {
                for x in 0..<columns {
                    let origin = CGPoint(x: CGFloat(x) * step, y: CGFloat(y) * step)
                    switch pattern {
                    case .checker:
                        if (x + y) % 2 == 0 {
                            context.fill(Path(CGRect(x: origin.x, y: origin.y, width: step, height: step)),
                                         with: .color(accent.opacity(0.055)))
                        }
                    case .confetti:
                        if (x * 5 + y * 7) % 6 == 0 {
                            let width: CGFloat = (x + y) % 3 == 0 ? 7 : 4
                            context.fill(Path(CGRect(x: origin.x + 6, y: origin.y + 6, width: width, height: width)),
                                         with: .color(accent.opacity(0.27)))
                        }
                    case .stars, .garden, .matchTheme:
                        if (x * 3 + y * 5) % (pattern == .garden ? 14 : 9) == 0 {
                            let cx = origin.x + 8, cy = origin.y + 8
                            for rect in [CGRect(x: cx + 3, y: cy, width: 3, height: 9),
                                         CGRect(x: cx, y: cy + 3, width: 9, height: 3)] {
                                context.fill(Path(rect), with: .color(accent.opacity(0.24)))
                            }
                        }
                    case .plain, .jadeClouds, .starfield, .petals: break
                    }
                }
            }
            if pattern == .stars || pattern == .garden || pattern == .matchTheme {
                // Tiny garland along the widget edge rather than a thick solid band.
                for x in stride(from: CGFloat(16), through: size.width - 10, by: 37) {
                    context.fill(Path(CGRect(x: x, y: 3, width: 2, height: 6)), with: .color(accent.opacity(0.33)))
                    context.fill(Path(CGRect(x: x - 2, y: 5, width: 6, height: 2)), with: .color(accent.opacity(0.33)))
                    context.fill(Path(CGRect(x: x + 5, y: size.height - 8, width: 3, height: 3)),
                                 with: .color(accent.opacity(0.25)))
                }
                let cloud = [CGRect(x: 10, y: 8, width: 18, height: 5),
                             CGRect(x: 16, y: 3, width: 20, height: 5),
                             CGRect(x: 8, y: 13, width: 32, height: 5)]
                for rect in cloud {
                    context.fill(Path(rect), with: .color(.white.opacity(0.34)))
                    context.fill(Path(rect.offsetBy(dx: size.width - 55, dy: size.height - 36)),
                                 with: .color(.white.opacity(0.22)))
                }
            }
            if pattern == .garden {
                let mid = size.width / 2
                let bottom = size.height - 5
                let castle = [CGRect(x: mid - 25, y: bottom - 46, width: 50, height: 44),
                              CGRect(x: mid - 35, y: bottom - 59, width: 14, height: 57),
                              CGRect(x: mid + 21, y: bottom - 59, width: 14, height: 57),
                              CGRect(x: mid - 16, y: bottom - 66, width: 32, height: 21)]
                for rect in castle {
                    context.fill(Path(rect), with: .color(accent.opacity(0.17)))
                }
                for x in stride(from: CGFloat(7), to: size.width, by: 19) {
                    context.fill(Path(CGRect(x: x, y: bottom - 8, width: 2, height: 8)),
                                 with: .color(accent.opacity(0.28)))
                    context.fill(Path(CGRect(x: x - 2, y: bottom - 11, width: 6, height: 4)),
                                 with: .color(.white.opacity(0.72)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Subtle clouds, stitched dither and sparkles inside each shortcut card.
struct WidgetTileBackdrop: View {
    let tile: Color
    let background: Color
    let accent: Color
    let pattern: LauncherPattern

    var body: some View {
        ZStack {
            LinearGradient(colors: [tile, background.opacity(0.66)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { context, size in
                guard pattern != .plain else { return }
                for y in stride(from: CGFloat(9), to: size.height, by: 15) {
                    for x in stride(from: CGFloat(8), to: size.width, by: 16) {
                        context.fill(Path(CGRect(x: x, y: y, width: 2, height: 2)),
                                     with: .color(accent.opacity(0.08)))
                    }
                }
                let cloud = [CGRect(x: 6, y: size.height - 19, width: 17, height: 4),
                             CGRect(x: 11, y: size.height - 23, width: 18, height: 4),
                             CGRect(x: 3, y: size.height - 15, width: 30, height: 4)]
                for rect in cloud { context.fill(Path(rect), with: .color(.white.opacity(0.15))) }
                let point = CGPoint(x: size.width - 17, y: size.height - 22)
                for rect in [CGRect(x: point.x + 3, y: point.y, width: 2, height: 8),
                             CGRect(x: point.x, y: point.y + 3, width: 8, height: 2)] {
                    context.fill(Path(rect), with: .color(accent.opacity(0.16)))
                }
                if pattern == .stars || pattern == .garden {
                    for x in [CGFloat(11), size.width - 14] {
                        let y = size.height - 15
                        context.fill(Path(CGRect(x: x, y: y - 8, width: 2, height: 10)),
                                     with: .color(accent.opacity(0.28)))
                        for petal in [CGRect(x: x - 3, y: y - 12, width: 3, height: 3),
                                      CGRect(x: x + 2, y: y - 12, width: 3, height: 3),
                                      CGRect(x: x - 1, y: y - 15, width: 3, height: 3),
                                      CGRect(x: x - 1, y: y - 9, width: 3, height: 3)] {
                            context.fill(Path(petal), with: .color(.white.opacity(0.65)))
                        }
                        context.fill(Path(CGRect(x: x, y: y - 12, width: 2, height: 2)),
                                     with: .color(accent.opacity(0.32)))
                    }
                }
                if pattern == .garden {
                    let cx = size.width / 2
                    let y = size.height - 57
                    for rect in [CGRect(x: cx - 14, y: y + 18, width: 28, height: 25),
                                 CGRect(x: cx - 20, y: y + 9, width: 8, height: 34),
                                 CGRect(x: cx + 12, y: y + 9, width: 8, height: 34),
                                 CGRect(x: cx - 7, y: y + 5, width: 14, height: 15),
                                 CGRect(x: cx - 20, y: y + 4, width: 8, height: 3),
                                 CGRect(x: cx + 12, y: y + 4, width: 8, height: 3)] {
                        context.fill(Path(rect), with: .color(accent.opacity(0.18)))
                    }
                    context.fill(Path(CGRect(x: cx - 3, y: y + 33, width: 6, height: 10)),
                                 with: .color(background.opacity(0.58)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
