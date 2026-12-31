import SwiftUI
import WidgetKit

private enum StudioStore {
    static let group = DaydreamAppGroup.identifier
    static let defaults = UserDefaults(suiteName: group) ?? .standard
    private static let keys = ["widgetBackgroundHex", "widgetTileHex", "widgetInkHex", "widgetBorderHex"]

    static func restoreIfNeeded() {
        guard let shared = UserDefaults(suiteName: group) else { return }
        for key in keys where shared.object(forKey: key) == nil {
            // Older iloader builds fell back to the app's private defaults.
            if let saved = UserDefaults.standard.object(forKey: "savedWidget.\(key)")
                ?? UserDefaults.standard.object(forKey: key) {
                shared.set(saved, forKey: key)
            }
        }
    }

    static func backUp() {
        for key in keys {
            if let value = defaults.object(forKey: key) {
                UserDefaults.standard.set(value, forKey: "savedWidget.\(key)")
            }
        }
    }
}

private extension Color {
    init(studioHex: String) {
        let clean = studioHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let rgb = UInt32(clean, radix: 16) ?? 0xFFF0F7
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255, opacity: 1)
    }

    var studioHex: String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(format: "%02X%02X%02X",
                      Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }
}

struct WidgetStudioView: View {
    @AppStorage("widgetBackgroundHex", store: StudioStore.defaults) private var backgroundHex = "FFF0F7"
    @AppStorage("widgetTileHex", store: StudioStore.defaults) private var tileHex = "FFD7E7"
    @AppStorage("widgetInkHex", store: StudioStore.defaults) private var inkHex = "4B3560"
    @AppStorage("widgetBorderHex", store: StudioStore.defaults) private var borderHex = "644878"
    @State private var refreshTask: Task<Void, Never>?
    @State private var refreshPending = false
    private let caption = Color(red: 0.28, green: 0.20, blue: 0.37)

    private func binding(_ hex: Binding<String>) -> Binding<Color> {
        Binding(get: { Color(studioHex: hex.wrappedValue) },
                set: { hex.wrappedValue = $0.studioHex })
    }

    private func refreshSoon() {
        refreshPending = true
        refreshTask?.cancel()
        refreshTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            reloadWidgets()
            refreshPending = false
        }
    }

    private func reloadWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: "DaydreamHubLauncher")
        WidgetCenter.shared.reloadTimelines(ofKind: MusicWidgetState.widgetKind)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        PixelArt.star().frame(width: 26, height: 26)
                        Text("Make it yours")
                            .font(.custom("PixelifySans-Regular", size: 28, relativeTo: .title))
                    }
                    Text("Create a personal color palette for your launcher and music widgets.")
                        .font(.custom("PixelifySans-Regular", size: 16, relativeTo: .body))
                }
                .studioPanel(Color.white.opacity(0.86))

                NavigationLink {
                    ThemePacksView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "paintpalette.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(caption)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Theme Packs")
                                .font(.custom("PixelifySans-Regular", size: 19, relativeTo: .headline))
                            Text("Choose or customize your widget look")
                                .font(.custom("PixelifySans-Regular", size: 14, relativeTo: .subheadline))
                                .opacity(0.8)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(caption)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(red: 1, green: 0.92, blue: 0.84), in: RoundedRectangle(cornerRadius: 21))
                    .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white, lineWidth: 3))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 14) {
                    Text("Personal palette")
                        .font(.custom("PixelifySans-Regular", size: 21, relativeTo: .headline))
                    ColorPicker("Background", selection: binding($backgroundHex), supportsOpacity: false)
                    ColorPicker("Shortcut tiles", selection: binding($tileHex), supportsOpacity: false)
                    ColorPicker("Text & icons", selection: binding($inkHex), supportsOpacity: false)
                    ColorPicker("Frames", selection: binding($borderHex), supportsOpacity: false)
                    HStack(spacing: 8) {
                        sample(PixelArt.gift(), "Birthdays")
                        sample(PixelArt.music(), "Music")
                        sample(PixelArt.photos(), "Photos")
                    }
                    .padding(9)
                    .background(Color(studioHex: backgroundHex), in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(studioHex: borderHex), lineWidth: 2))
                    Text("Quick Launcher uses these colors only when its Theme is Personal Colors (set in Edit Widget). Music widget uses them automatically. iOS can take a moment to refresh.")
                        .font(.custom("PixelifySans-Regular", size: 13, relativeTo: .caption))
                }
                .studioPanel(Color(red: 0.93, green: 0.89, blue: 1))

                VStack(alignment: .leading, spacing: 10) {
                    Text("Use your colors")
                        .font(.custom("PixelifySans-Regular", size: 21, relativeTo: .headline))
                    Text("1. Long-press your Daydream widget on the Home Screen and tap Edit Widget.\n2. Choose Theme → Personal.\n3. Pick its shortcuts, background pattern, frame style, icon style and whether to show labels.")
                        .font(.custom("PixelifySans-Regular", size: 15, relativeTo: .body))
                    if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: StudioStore.group) == nil {
                        Text("Theme sharing isn't available in this build. Sign the app and widget with the same registered App Group before using Personal colors.")
                            .font(.custom("PixelifySans-Regular", size: 13, relativeTo: .caption))
                            .foregroundStyle(.red)
                    }
                    Text("iOS controls the widget's outer shape. Frame Style only changes the design inside it.")
                        .font(.custom("PixelifySans-Regular", size: 13, relativeTo: .caption))
                }
                .studioPanel(Color(red: 0.86, green: 0.96, blue: 0.91))
            }
            .foregroundStyle(caption)
            .padding(18)
        }
        .background { PixelWallpaper().ignoresSafeArea() }
        .navigationTitle("Widget Studio")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { StudioStore.restoreIfNeeded() }
        .onChange(of: backgroundHex) { _, _ in StudioStore.backUp(); refreshSoon() }
        .onChange(of: tileHex) { _, _ in StudioStore.backUp(); refreshSoon() }
        .onChange(of: inkHex) { _, _ in StudioStore.backUp(); refreshSoon() }
        .onChange(of: borderHex) { _, _ in StudioStore.backUp(); refreshSoon() }
        .onDisappear {
            // A quick return to the Home Screen used to cancel the debounced refresh.
            refreshTask?.cancel()
            if refreshPending {
                reloadWidgets()
                refreshPending = false
            }
        }
    }

    private func sample(_ art: PixelSprite, _ title: String) -> some View {
        VStack(spacing: 4) {
            art.frame(width: 34, height: 34)
            Text(title).font(.custom("PixelifySans-Regular", size: 12)).lineLimit(1).minimumScaleFactor(0.65)
        }
        .foregroundStyle(Color(studioHex: inkHex))
        .frame(maxWidth: .infinity).frame(height: 75)
        .background(Color(studioHex: tileHex), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(studioHex: borderHex), lineWidth: 2))
    }
}

private extension View {
    func studioPanel(_ fill: Color) -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white, lineWidth: 3))
    }
}
