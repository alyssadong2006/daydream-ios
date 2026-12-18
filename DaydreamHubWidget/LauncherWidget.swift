import SwiftUI
import WidgetKit

struct LauncherEntry: TimelineEntry {
    let date: Date
    let config: LauncherIntent
}

struct LauncherProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> LauncherEntry { LauncherEntry(date: .now, config: LauncherIntent()) }
    func snapshot(for configuration: LauncherIntent, in context: Context) async -> LauncherEntry {
        LauncherEntry(date: .now, config: configuration)
    }
    func timeline(for configuration: LauncherIntent, in context: Context) async -> Timeline<LauncherEntry> {
        Timeline(entries: [LauncherEntry(date: .now, config: configuration)], policy: .never)
    }
}

private extension Color {
    init?(widgetHex: String?) {
        guard let widgetHex, widgetHex.count == 6,
              let rgb = UInt32(widgetHex, radix: 16) else { return nil }
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255, opacity: 1)
    }
}

private struct Palette {
    let bg: Color, tile: Color, ink: Color, border: Color
    /// Set for theme-pack looks; supplies the illustration and default motif.
    var pack: ThemePack? = nil

    init(bg: Color, tile: Color, ink: Color, border: Color, pack: ThemePack? = nil) {
        self.bg = bg; self.tile = tile; self.ink = ink; self.border = border; self.pack = pack
    }

    init(pack: ThemePack) {
        self.init(bg: Color(themeHex: pack.widgetBackground), tile: Color(themeHex: pack.widgetTile),
                  ink: Color(themeHex: pack.widgetInk), border: Color(themeHex: pack.widgetBorder), pack: pack)
    }

    /// Background pattern after resolving "Match Theme".
    func pattern(_ chosen: LauncherPattern) -> LauncherPattern {
        guard chosen == .matchTheme else { return chosen }
        return pack.flatMap { LauncherPattern(rawValue: $0.widgetMotif.rawValue) } ?? .stars
    }

    var hasArt: Bool { pack.map { $0.illustration != .none } ?? false }

    init(_ theme: LauncherTheme) { self = Palette.resolve(theme) }

    private static func resolve(_ theme: LauncherTheme) -> Palette {
        switch theme {
        case .activePack: return ThemePackStore.active().map(Palette.init(pack:)) ?? resolve(.pink)
        case .danHeng: return Palette(pack: .danHeng)
        case .starrySky: return Palette(pack: .starrySky)
        case .flowery: return Palette(pack: .flowery)
        case .pink:
            return Palette(bg: Color(red: 1, green: 0.89, blue: 0.94),
                           tile: Color(red: 1, green: 0.75, blue: 0.86),
                           ink: Color(red: 0.30, green: 0.19, blue: 0.36),
                           border: Color(red: 0.48, green: 0.29, blue: 0.47))
        case .mint:
            return Palette(bg: Color(red: 0.85, green: 0.97, blue: 0.91),
                           tile: Color(red: 0.66, green: 0.91, blue: 0.79),
                           ink: Color(red: 0.17, green: 0.34, blue: 0.29),
                           border: Color(red: 0.25, green: 0.47, blue: 0.37))
        case .lavender:
            return Palette(bg: Color(red: 0.93, green: 0.88, blue: 1),
                           tile: Color(red: 0.82, green: 0.74, blue: 0.96),
                           ink: Color(red: 0.28, green: 0.20, blue: 0.40),
                           border: Color(red: 0.42, green: 0.30, blue: 0.56))
        case .butter:
            return Palette(bg: Color(red: 1, green: 0.97, blue: 0.82),
                           tile: Color(red: 1, green: 0.88, blue: 0.58),
                           ink: Color(red: 0.37, green: 0.29, blue: 0.23),
                           border: Color(red: 0.58, green: 0.41, blue: 0.30))
        case .sky:
            return Palette(bg: Color(red: 0.86, green: 0.95, blue: 1),
                           tile: Color(red: 0.65, green: 0.85, blue: 1),
                           ink: Color(red: 0.19, green: 0.29, blue: 0.43),
                           border: Color(red: 0.26, green: 0.42, blue: 0.61))
        case .peach:
            return Palette(bg: Color(red: 1, green: 0.91, blue: 0.84),
                           tile: Color(red: 1, green: 0.78, blue: 0.69),
                           ink: Color(red: 0.40, green: 0.22, blue: 0.29),
                           border: Color(red: 0.62, green: 0.37, blue: 0.39))
        case .midnight:
            return Palette(bg: Color(red: 0.15, green: 0.13, blue: 0.25),
                           tile: Color(red: 0.28, green: 0.23, blue: 0.40),
                           ink: Color(red: 1, green: 0.97, blue: 0.84),
                           border: Color(red: 0.84, green: 0.69, blue: 1))
        case .cream:
            return Palette(bg: Color(red: 1, green: 0.98, blue: 0.92),
                           tile: Color(red: 0.96, green: 0.89, blue: 0.78),
                           ink: Color(red: 0.34, green: 0.27, blue: 0.39),
                           border: Color(red: 0.54, green: 0.43, blue: 0.51))
        case .personal:
            let settings = UserDefaults(suiteName: DaydreamAppGroup.identifier)
            let ink = Color(widgetHex: settings?.string(forKey: "widgetInkHex")) ?? Color(red: 0.29, green: 0.21, blue: 0.38)
            return Palette(bg: Color(widgetHex: settings?.string(forKey: "widgetBackgroundHex")) ?? Color(red: 1, green: 0.94, blue: 0.97),
                           tile: Color(widgetHex: settings?.string(forKey: "widgetTileHex")) ?? Color(red: 1, green: 0.84, blue: 0.91),
                           ink: ink,
                           border: Color(widgetHex: settings?.string(forKey: "widgetBorderHex")) ?? ink)
        }
    }
}

private struct ShortcutArt: View {
    let destination: LauncherDestination
    let style: LauncherIconStyle
    let size: CGFloat

    @ViewBuilder var body: some View {
        if style == .pixel {
            Group {
                switch destination {
                case .birthdays: PixelArt.gift()
                case .music: PixelArt.music()
                case .photos: PixelArt.photos()
                case .widgetStudio: PixelArt.star()
                case .keyboard: PixelArt.keyboard()
                case .themes: PixelArt.palette()
                }
            }
            .frame(width: size, height: size)
        } else {
            Image(systemName: destination.symbol)
                .font(.system(size: size * 0.7, weight: .bold))
                .frame(width: size, height: size)
        }
    }
}

private struct Tile: View {
    let dest: LauncherDestination
    let p: Palette
    let iconStyle: LauncherIconStyle
    let tileShape: LauncherTileShape
    let frameStyle: LauncherFrame
    let pattern: LauncherPattern
    let showLabels: Bool
    var big = false
    var body: some View {
        let radius: CGFloat = tileShape == .square || frameStyle == .pixel ? 3 : 16
        Link(destination: dest.url) {
            VStack(spacing: 5) {
                HStack {
                    PixelArt.star(p.border.opacity(0.75)).frame(width: 11, height: 11)
                    Spacer(minLength: 0)
                    if frameStyle != .soft {
                        PixelArt.heart().frame(width: 10, height: 9)
                    }
                }
                ShortcutArt(destination: dest, style: iconStyle, size: big ? 48 : 37)
                if showLabels {
                    Text(dest.title).font(.custom("PixelifySans-Regular", size: big ? 16 : 13))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5).padding(.top, 5)
            .foregroundStyle(p.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                WidgetTileBackdrop(tile: p.tile, background: p.bg, accent: p.border, pattern: pattern)
                    .clipShape(RoundedRectangle(cornerRadius: radius))
            }
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(p.border.opacity(0.82),
                lineWidth: frameStyle == .soft ? 0.7 : frameStyle == .sticker ? 1.4 : 1.7))
            .overlay {
                if frameStyle == .double {
                    RoundedRectangle(cornerRadius: max(1, radius - 3)).inset(by: 3)
                        .strokeBorder(p.border.opacity(0.48), lineWidth: 0.75)
                } else if frameStyle == .sticker {
                    RoundedRectangle(cornerRadius: radius + 1).inset(by: -1)
                        .strokeBorder(.white.opacity(0.8), lineWidth: 1)
                }
            }
            .shadow(color: p.border.opacity(frameStyle == .soft ? 0.08 : 0.15),
                    radius: frameStyle == .soft ? 2 : 1,
                    x: frameStyle == .sticker ? 1 : 0, y: frameStyle == .sticker ? 1 : 2)
        }
        .accessibilityLabel("Open \(dest.title)")
    }
}

/// Framed illustration panel used by theme packs (pixel art or the pack's own photo).
private struct ArtPanel: View {
    let pack: ThemePack
    let p: Palette
    let frameStyle: LauncherFrame
    let tileShape: LauncherTileShape
    var caption: String? = nil

    var body: some View {
        let radius: CGFloat = tileShape == .square || frameStyle == .pixel ? 3 : 16
        ZStack(alignment: .bottom) {
            if pack.illustration == .photo {
                Color.clear.overlay { ThemeIllustrationView(pack: pack) }.clipped()
            } else {
                ThemeIllustrationView(pack: pack).padding(6)
            }
            if let caption {
                Text(caption).font(.custom("PixelifySans-Regular", size: 11))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(p.ink)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(p.tile.opacity(0.86), in: Capsule())
                    .padding(.bottom, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(colors: [p.tile.opacity(0.75), p.bg.opacity(0.4)], startPoint: .top, endPoint: .bottom)
        }
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(p.border.opacity(0.82),
            lineWidth: frameStyle == .soft ? 0.7 : 1.7))
        .accessibilityHidden(true)
    }
}

struct LauncherView: View {
    @Environment(\.widgetFamily) var family
    let entry: LauncherEntry

    private func tile(_ d: LauncherDestination) -> some View {
        let c = entry.config
        let p = Palette(c.theme)
        return Tile(dest: d, p: p, iconStyle: c.iconStyle, tileShape: c.tileShape, frameStyle: c.frameStyle,
                    pattern: p.pattern(c.pattern), showLabels: c.showLabels, big: true)
    }

    var body: some View {
        let c = entry.config
        let p = Palette(c.theme)
        let pattern = p.pattern(c.pattern)
        let art = c.showIllustration && p.hasArt ? p.pack : nil
        let backdrop = WidgetBackdrop(background: p.bg, accent: p.border, pattern: pattern)
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                ShortcutArt(destination: c.primary, style: c.iconStyle, size: 26)
            }
            .widgetURL(c.primary.url)
            .accessibilityLabel("Open \(c.primary.title)")
            .containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                ShortcutArt(destination: c.primary, style: c.iconStyle, size: 24)
                VStack(alignment: .leading) {
                    if c.showLabels { Text(c.primary.title).font(.custom("PixelifySans-Regular", size: 16)) }
                    Text("Daydream").font(.custom("PixelifySans-Regular", size: 12))
                }
                Spacer(minLength: 0)
            }
            .widgetURL(c.primary.url)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Open \(c.primary.title)")
            .containerBackground(.clear, for: .widget)
        case .systemMedium:
            HStack(spacing: 10) {
                if let art {
                    ArtPanel(pack: art, p: p, frameStyle: c.frameStyle, tileShape: c.tileShape)
                        .frame(maxWidth: .infinity)
                    tile(c.primary)
                    tile(c.second)
                } else {
                    tile(c.primary)
                    tile(c.second)
                    tile(c.third)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .containerBackground(for: .widget) { backdrop }
        case .systemLarge:
            let items = [c.primary, c.second, c.third, c.fourth, c.fifth]
            Grid(horizontalSpacing: 9, verticalSpacing: 9) {
                GridRow { tile(items[0]); tile(items[1]) }
                GridRow { tile(items[2]); tile(items[3]) }
                GridRow {
                    tile(items[4])
                    if let art {
                        ArtPanel(pack: art, p: p, frameStyle: c.frameStyle, tileShape: c.tileShape,
                                 caption: c.showLabels ? art.name : nil)
                    } else {
                        VStack(spacing: 5) {
                            PixelArt.star(p.border).frame(width: 27, height: 27)
                            Text("Daydream").font(.custom("PixelifySans-Regular", size: 16))
                        }
                        .foregroundStyle(p.ink)
                    }
                }
            }
            .padding(12)
            .containerBackground(for: .widget) { backdrop }
        default:
            Group {
                if let art {
                    ZStack(alignment: .topLeading) {
                        ArtPanel(pack: art, p: p, frameStyle: c.frameStyle, tileShape: c.tileShape)
                        HStack(spacing: 4) {
                            ShortcutArt(destination: c.primary, style: c.iconStyle, size: 24)
                            if c.showLabels {
                                Text(c.primary.title).font(.custom("PixelifySans-Regular", size: 12))
                                    .lineLimit(1).minimumScaleFactor(0.6)
                            }
                        }
                        .foregroundStyle(p.ink)
                        .padding(.horizontal, 5).padding(.vertical, 3)
                        .background(p.tile.opacity(0.9), in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(p.border.opacity(0.7), lineWidth: 1))
                        .padding(6)
                    }
                    .padding(9)
                } else {
                    VStack(spacing: 6) {
                        ShortcutArt(destination: c.primary, style: c.iconStyle, size: 60)
                        if c.showLabels {
                            Text(c.primary.title).font(.custom("PixelifySans-Regular", size: 16))
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .foregroundStyle(p.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(12)
                    .overlay {
                        RoundedRectangle(cornerRadius: c.frameStyle == .pixel ? 3 : 16)
                            .inset(by: 8)
                            .strokeBorder(p.border.opacity(0.85), lineWidth: c.frameStyle == .soft ? 1 : 2)
                    }
                }
            }
            .widgetURL(c.primary.url)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Open \(c.primary.title)")
            .containerBackground(for: .widget) { backdrop }
        }
    }
}

struct LauncherWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "DaydreamHubLauncher", intent: LauncherIntent.self, provider: LauncherProvider()) {
            LauncherView(entry: $0)
        }
        .configurationDisplayName("Quick Launcher")
        .description("Open Daydream shortcuts with your theme pack.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}
