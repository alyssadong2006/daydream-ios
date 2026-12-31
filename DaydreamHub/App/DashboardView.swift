import SwiftUI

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
                let sceneHeight = max(size.height, size.width * 1.78)

                ScrollView {
                    ZStack(alignment: .topLeading) {
                        artworkLink("HomeBirthday", title: "Birthdays", route: .birthdays,
                                    width: 0.43, aspectRatio: 0.75, centerX: 0.28, top: 0.10,
                                    in: size, sceneHeight: sceneHeight)
                        artworkLink("HomeBackup", title: "Backup", route: .backup,
                                    width: 0.32, aspectRatio: 1, centerX: 0.81, top: 0.02,
                                    in: size, sceneHeight: sceneHeight)
                        artworkLink("HomeMusic", title: "Music", route: .music,
                                    width: 0.48, aspectRatio: 4.0 / 3.0, centerX: 0.75, top: 0.25,
                                    in: size, sceneHeight: sceneHeight)
                        artworkLink("HomePhotos", title: "Photos", route: .photos,
                                    width: 0.42, aspectRatio: 1, centerX: 0.28, top: 0.49,
                                    in: size, sceneHeight: sceneHeight)
                        artworkLink("HomeWidgets", title: "Widgets", route: .widgetStudio,
                                    width: 0.36, aspectRatio: 0.75, centerX: 0.79, top: 0.48,
                                    in: size, sceneHeight: sceneHeight)
                        artworkLink("HomeKeyboard", title: "Keyboard", route: .keyboard,
                                    width: 0.90, aspectRatio: 1365.0 / 768.0, centerX: 0.50, top: 0.71,
                                    in: size, sceneHeight: sceneHeight)

                        NavigationLink(value: HubRoute.themes) {
                            Label("Themes", systemImage: "paintpalette.fill")
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .foregroundStyle(Color(red: 0.30, green: 0.22, blue: 0.40))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(.white.opacity(0.88), in: Capsule())
                                .overlay(Capsule().strokeBorder(.white, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Theme Packs")
                        .position(x: size.width * 0.52, y: sceneHeight * 0.055)
                    }
                    .frame(width: size.width, height: sceneHeight)
                }
                .scrollContentBackground(.hidden)
                .scrollIndicators(.hidden)
            }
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
        .background {
            Image("HomeBackground")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
        }
    }

    private func artworkLink(
        _ image: String,
        title: String,
        route: HubRoute,
        width: CGFloat,
        aspectRatio: CGFloat,
        centerX: CGFloat,
        top: CGFloat,
        in size: CGSize,
        sceneHeight: CGFloat
    ) -> some View {
        let tileWidth = size.width * width
        let tileHeight = tileWidth / aspectRatio

        return NavigationLink(value: route) {
            Image(image)
                .resizable()
                .scaledToFit()
                .frame(width: tileWidth, height: tileHeight)
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint("Opens \(title)")
        .position(x: size.width * centerX, y: sceneHeight * top + tileHeight / 2)
    }

    private func navigate(to destination: HubRoute?) {
        guard let destination else { return }
        path = NavigationPath()
        path.append(destination)
        deepLink = nil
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
