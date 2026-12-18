import AppIntents
import SwiftUI
import WidgetKit

struct MusicWidgetEntry: TimelineEntry {
    let date: Date
    let state: MusicWidgetState
}

struct MusicWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> MusicWidgetEntry {
        MusicWidgetEntry(date: .now, state: MusicWidgetState(title: "Dreamy Song", artist: "Daydream", isPlaying: false, hasTracks: true, savedAt: .now))
    }
    func getSnapshot(in context: Context, completion: @escaping (MusicWidgetEntry) -> Void) {
        completion(MusicWidgetEntry(date: .now, state: MusicWidgetState.read()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<MusicWidgetEntry>) -> Void) {
        let now = Date()
        let state = MusicWidgetState.read()
        var entries = [MusicWidgetEntry(date: now, state: state)]
        if state.isPlaying {
            let expiry = state.savedAt.addingTimeInterval(MusicWidgetState.staleInterval)
            if expiry > now {
                var paused = state
                paused.isPlaying = false
                entries.append(MusicWidgetEntry(date: expiry, state: paused))
            }
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

private enum Pastel {
    private static func saved(_ key: String, fallback: Color) -> Color {
        guard let hex = UserDefaults(suiteName: MusicWidgetState.suiteName)?.string(forKey: key),
              hex.count == 6, let rgb = UInt32(hex, radix: 16) else { return fallback }
        return Color(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                     green: Double((rgb >> 8) & 255) / 255,
                     blue: Double(rgb & 255) / 255, opacity: 1)
    }
    static var bg: Color { saved("widgetBackgroundHex", fallback: Color(red: 0.92, green: 0.89, blue: 1)) }
    static var tile: Color { saved("widgetTileHex", fallback: Color(red: 0.84, green: 0.76, blue: 0.96)) }
    static var ink: Color { saved("widgetInkHex", fallback: Color(red: 0.24, green: 0.17, blue: 0.35)) }
    static var border: Color { saved("widgetBorderHex", fallback: Color(red: 0.41, green: 0.31, blue: 0.54)) }
}

private struct PixelButton: View {
    let action: MusicWidgetAction
    let symbol: String
    let label: String
    let enabled: Bool
    var size: CGFloat = 34

    var body: some View {
        Button(intent: MusicWidgetControlIntent(action: action)) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .heavy))
                .foregroundStyle(Pastel.ink)
                .frame(width: size, height: size)
                .background(Pastel.tile)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Pastel.border, lineWidth: 1.5))
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

struct MusicWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let state: MusicWidgetState
    /// The applied theme pack supplies the motif and the medium widget's illustration.
    private let pack = ThemePackStore.active()

    private var subtitle: String {
        if !state.hasTracks { return "Import music in app" }
        return state.artist?.isEmpty == false ? state.artist! : (state.isPlaying ? "Playing" : "Paused")
    }

    var body: some View {
        Group {
            if family == .systemMedium { medium } else { small }
        }
        .containerBackground(for: .widget) {
            WidgetBackdrop(background: Pastel.bg, accent: Pastel.border,
                           pattern: pack.flatMap { LauncherPattern(rawValue: $0.widgetMotif.rawValue) } ?? .stars)
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(!state.hasTracks ? "♪ MUSIC BOX" : state.isPlaying ? "♪ NOW PLAYING" : "♪ PAUSED")
                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                .foregroundStyle(Pastel.border)
            Text(state.title).font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Pastel.ink).lineLimit(2)
            Text(subtitle).font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Pastel.ink.opacity(0.7)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                PixelArt.music().frame(width: 30, height: 30)
                info
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                controls(size: 33)
                Spacer(minLength: 0)
            }
        }
        .padding(10)
    }

    private var medium: some View {
        HStack(spacing: 16) {
            if let pack, pack.illustration != .none {
                ThemeIllustrationView(pack: pack)
                    .frame(width: 84, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Pastel.border, lineWidth: 1.5))
                    .overlay(alignment: .bottomTrailing) {
                        PixelArt.music().frame(width: 24, height: 24).offset(x: 5, y: 5)
                    }
                    .accessibilityHidden(true)
            } else {
                PixelArt.music().frame(width: 64, height: 64)
            }
            VStack(alignment: .leading, spacing: 9) {
                info
                HStack(spacing: 12) {
                    controls(size: 43)
                }
            }
        }
        .padding(13)
    }

    @ViewBuilder private func controls(size: CGFloat) -> some View {
        PixelButton(action: .previous, symbol: "backward.fill", label: "Previous", enabled: state.hasTracks, size: size)
        PixelButton(action: .toggle, symbol: state.isPlaying ? "pause.fill" : "play.fill",
                    label: state.isPlaying ? "Pause" : "Play", enabled: state.hasTracks, size: size)
        PixelButton(action: .next, symbol: "forward.fill", label: "Next", enabled: state.hasTracks, size: size)
    }
}

struct MusicWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: MusicWidgetState.widgetKind, provider: MusicWidgetProvider()) { entry in
            MusicWidgetView(state: entry.state)
        }
        .configurationDisplayName("Music")
        .description("Play, pause, and skip your Daydream music.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
