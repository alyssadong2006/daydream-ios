import SwiftUI
import ImageIO
import OSLog
import UIKit

enum HubRoute: String, Hashable {
    case birthdays, music, photos, keyboard, themes, backup
    // Keep the old URL working for previously installed Quick Launcher widgets.
    case widgetStudio = "appearance"
}

struct DashboardView: View {
    @ObservedObject var birthdays: BirthdayStore
    @ObservedObject var music: MusicLibrary
    @ObservedObject var google: GoogleCalendarService
    @Binding var deepLink: HubRoute?
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { geometry in
                let size = geometry.size
                let canvasScale = min(size.width / 768, size.height / 1365)
                let canvasWidth = 768 * canvasScale
                let canvasHeight = 1365 * canvasScale
                let canvasOrigin = CGPoint(x: (size.width - canvasWidth) / 2,
                                           y: (size.height - canvasHeight) / 2)

                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 0.91, green: 0.72, blue: 0.87),
                            Color(red: 0.75, green: 0.83, blue: 0.94),
                            Color(red: 0.67, green: 0.57, blue: 0.78)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)

                    Image("HomeBackground")
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)

                    HomeBorderAnimationView()
                        .frame(width: size.width, height: size.height)
                        .opacity(0.72)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)

                    ForEach(["HomeBirthday", "HomeBackup", "HomeMusic", "HomePhotos", "HomeWidgets", "HomeKeyboard"], id: \.self) { name in
                        Image(name)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: size.width, height: size.height)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }

                    artworkButton(title: "Birthdays", route: .birthdays, bounds: (51, 154, 347, 601),
                                  scale: canvasScale, origin: canvasOrigin)
                    artworkButton(title: "Backup", route: .backup, bounds: (488, 7, 749, 297),
                                  scale: canvasScale, origin: canvasOrigin)
                    artworkButton(title: "Music", route: .music, bounds: (369, 331, 739, 641),
                                  scale: canvasScale, origin: canvasOrigin)
                    artworkButton(title: "Photos", route: .photos, bounds: (23, 701, 373, 1038),
                                  scale: canvasScale, origin: canvasOrigin)
                    artworkButton(title: "Widgets", route: .widgetStudio, bounds: (439, 673, 679, 1045),
                                  scale: canvasScale, origin: canvasOrigin)
                    artworkButton(title: "Keyboard", route: .keyboard, bounds: (79, 1071, 689, 1330),
                                  scale: canvasScale, origin: canvasOrigin)
                }
                .frame(width: size.width, height: size.height)
            }
            .ignoresSafeArea()
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(for: HubRoute.self) { route in
                switch route {
                case .birthdays: BirthdaysView(store: birthdays, google: google)
                case .music: MusicView(library: music)
                case .photos: PhotoCleanupView()
                case .widgetStudio: WidgetStudioView()
                case .keyboard: KeyboardGuideView()
                case .themes: ThemePacksView()
                case .backup: BackupView(birthdays: birthdays, music: music)
                }
            }
            .onChange(of: deepLink) { _, destination in navigate(to: destination) }
            .onAppear { navigate(to: deepLink) }
        }
    }

    private func artworkButton(
        title: String,
        route: HubRoute,
        bounds: (CGFloat, CGFloat, CGFloat, CGFloat),
        scale: CGFloat,
        origin: CGPoint
    ) -> some View {
        Button {
            path.append(route)
        } label: {
            Rectangle()
                .fill(Color.clear)
                .contentShape(Rectangle())
                .frame(width: (bounds.2 - bounds.0) * scale,
                       height: (bounds.3 - bounds.1) * scale)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint("Opens \(title)")
        .position(x: origin.x + (bounds.0 + bounds.2) * scale / 2,
                  y: origin.y + (bounds.1 + bounds.3) * scale / 2)
    }

    private func navigate(to destination: HubRoute?) {
        guard let destination else { return }
        path = NavigationPath()
        path.append(destination)
        deepLink = nil
    }
}

@MainActor
private struct HomeBorderAnimationView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIImageView {
        let imageView = UIImageView()
        imageView.contentMode = .scaleToFill
        imageView.backgroundColor = .clear
        imageView.isOpaque = false
        imageView.isUserInteractionEnabled = false
        let animation = HomeBorderAnimation.frames
        imageView.animationImages = animation.images
        imageView.animationDuration = animation.duration
        imageView.animationRepeatCount = 0
        if !animation.images.isEmpty { imageView.startAnimating() }
        return imageView
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {}
}

@MainActor
private enum HomeBorderAnimation {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "DaydreamHub",
        category: "HomeBorder"
    )

    static let frames: (images: [UIImage], duration: TimeInterval) = load()

    private static func load() -> (images: [UIImage], duration: TimeInterval) {
        guard let url = Bundle.main.url(forResource: "HomeBorder", withExtension: "gif") else {
            logger.error("The bundled HomeBorder.gif resource is missing.")
            return ([], 0)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            logger.error("The bundled HomeBorder.gif resource could not be read.")
            return ([], 0)
        }
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 1 else {
            logger.error("The bundled HomeBorder.gif has no animation frames.")
            return ([], 0)
        }

        var images: [UIImage] = []
        var duration: TimeInterval = 0
        for index in 1..<frameCount {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else {
                logger.error("Could not decode HomeBorder.gif frame \(index).")
                continue
            }
            images.append(UIImage(cgImage: cgImage))

            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gifProperties = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let unclampedDelay = (gifProperties?[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber)?.doubleValue
            let clampedDelay = (gifProperties?[kCGImagePropertyGIFDelayTime] as? NSNumber)?.doubleValue
            duration += max(unclampedDelay ?? clampedDelay ?? 0.1, 0.02)
        }
        return (images, duration)
    }
}

struct GoogleSettingsView: View {
    @ObservedObject var google: GoogleCalendarService
    @State private var error: String?
    private let ink = Color(red: 0.28, green: 0.20, blue: 0.38)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Label(google.isConnected ? "Google connected" : "Google Calendar", systemImage: "calendar")
                        .font(.custom("PixelifySans-Regular", size: 22, relativeTo: .title2))
                    Text(google.status).font(.custom("PixelifySans-Regular", size: 16, relativeTo: .body))
                    if !google.isConfigured {
                        Text("Setup needed before sign-in works")
                            .font(.custom("PixelifySans-Regular", size: 18, relativeTo: .headline))
                        Text("Google Calendar is not configured for this build. Add an iOS OAuth client ID and its matching callback URL scheme to project.yml, then regenerate and reinstall the app. You do not need to give the app your Google password.")
                            .font(.custom("PixelifySans-Regular", size: 15, relativeTo: .body))
                    } else if google.isConnected {
                        Button("Disconnect", role: .destructive) { google.signOut() }
                    } else {
                        Button("Sign in with Google") {
                            Task {
                                do { try await google.signIn() }
                                catch { self.error = error.localizedDescription }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.86, green: 0.95, blue: 1), in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white, lineWidth: 3))

                Text("Birthdays stay on your iPhone. After connecting, new birthdays sync when saved. For older entries, long-press each birthday and choose Sync to Google Calendar. If a sync fails offline, retry it when connected.")
                    .font(.custom("PixelifySans-Regular", size: 15, relativeTo: .body))
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 22))
            }
            .foregroundStyle(ink)
            .padding(20)
        }
        .background { PixelWallpaper().ignoresSafeArea() }
        .navigationTitle("Google Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Could not connect", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
    }
}
