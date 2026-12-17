import SwiftUI

enum HubRoute: String, Hashable {
    case birthdays, music, photos, appearance, keyboard
}

struct DashboardView: View {
    @ObservedObject var birthdays: BirthdayStore
    @ObservedObject var music: MusicLibrary
    @ObservedObject var google: GoogleCalendarService
    @Binding var deepLink: HubRoute?
    @State private var path = NavigationPath()

    @Environment(\.dynamicTypeSize) private var typeSize
    private var columns: [GridItem] {
        typeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]
    }
    private let textColor = Color(red: 0.30, green: 0.22, blue: 0.40)

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                        .padding(14)
                        .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    LazyVGrid(columns: columns, spacing: 16) {
                        NavigationLink {
                            BirthdaysView(store: birthdays, google: google)
                        } label: {
                            ModuleTile(art: PixelArt.gift(), title: "Birthdays", detail: "\(birthdays.birthdays.count) saved", fill: Color(red: 1, green: 0.88, blue: 0.92))
                        }
                        NavigationLink {
                            MusicView(library: music)
                        } label: {
                            ModuleTile(art: PixelArt.music(), title: "Music", detail: "Play offline", fill: Color(red: 0.91, green: 0.86, blue: 1))
                        }
                        NavigationLink {
                            PhotoCleanupView()
                        } label: {
                            ModuleTile(art: PixelArt.photos(), title: "Photos", detail: "Tidy up", fill: Color(red: 0.84, green: 0.94, blue: 1))
                        }
                        NavigationLink {
                            AppearanceView()
                        } label: {
                            ModuleTile(art: PixelArt.palette(), title: "Icons", detail: "Pick a look", fill: Color(red: 0.84, green: 0.97, blue: 0.90))
                        }
                    }
                    NavigationLink {
                        KeyboardGuideView()
                    } label: {
                        KeyboardBanner()
                    }
                    NavigationLink {
                        WidgetStudioView()
                    } label: {
                        WidgetStudioBanner()
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }
            .scrollContentBackground(.hidden)
            .background { PixelWallpaper() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text("Daydream").font(.custom("PixelifySans-Regular", size: 17, relativeTo: .headline)).foregroundStyle(textColor) } }
            .navigationDestination(for: HubRoute.self) { route in
                switch route {
                case .birthdays: BirthdaysView(store: birthdays, google: google)
                case .music: MusicView(library: music)
                case .photos: PhotoCleanupView()
                case .appearance: AppearanceView()
                case .keyboard: KeyboardGuideView()
                }
            }
            .onChange(of: deepLink) { _, destination in
                guard let destination else { return }
                path = NavigationPath()
                path.append(destination)
                deepLink = nil
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                PixelArt.star().frame(width: 18, height: 18)
                Text("My little world")
                    .font(.custom("PixelifySans-Regular", size: 30, relativeTo: .title))
                    .foregroundStyle(textColor)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                PixelArt.cloud().frame(width: 48, height: 22)
            }
            HStack(spacing: 8) {
                Text("Small things, made yours")
                    .font(.custom("PixelifySans-Regular", size: 15, relativeTo: .subheadline))
                    .foregroundStyle(textColor.opacity(0.75))
                    .lineLimit(1).minimumScaleFactor(0.7)
                PixelArt.heart().frame(width: 12, height: 10)
                Spacer(minLength: 4)
                PixelArt.star(Color(red: 0.80, green: 0.70, blue: 1)).frame(width: 12, height: 12)
                PixelArt.star(Color(red: 1, green: 0.74, blue: 0.83)).frame(width: 9, height: 9)
            }
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct KeyboardBanner: View {
    private let ink = Color(red: 0.30, green: 0.22, blue: 0.40)

    var body: some View {
        HStack(spacing: 16) {
            PixelArt.keyboard().frame(width: 84, height: 66)
            VStack(alignment: .leading, spacing: 2) {
                Text("Keyboard")
                    .font(.custom("PixelifySans-Regular", size: 18, relativeTo: .headline))
                    .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                Text("Set up your keyboard")
                    .font(.custom("PixelifySans-Regular", size: 13, relativeTo: .caption))
                    .foregroundStyle(ink.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 4)
            PixelArt.heart().frame(width: 18, height: 15)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Color(red: 1, green: 0.95, blue: 0.80), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 3))
        .shadow(color: ink.opacity(0.10), radius: 8, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Keyboard")
        .accessibilityValue("Set up your keyboard")
        .accessibilityAddTraits(.isButton)
    }
}

private struct WidgetStudioBanner: View {
    private let ink = Color(red: 0.30, green: 0.22, blue: 0.40)

    var body: some View {
        HStack(spacing: 16) {
            PixelArt.star().frame(width: 75, height: 70)
            VStack(alignment: .leading, spacing: 3) {
                Text("Widget Studio")
                    .font(.custom("PixelifySans-Regular", size: 18, relativeTo: .headline))
                    .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                Text("Paint your shortcuts")
                    .font(.custom("PixelifySans-Regular", size: 13, relativeTo: .caption))
                    .foregroundStyle(ink.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 4)
            PixelArt.heart().frame(width: 18, height: 16)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Color(red: 0.90, green: 0.86, blue: 1), in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.white, lineWidth: 3))
        .shadow(color: ink.opacity(0.10), radius: 8, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Widget Studio")
        .accessibilityValue("Customize your quick launcher colors")
        .accessibilityAddTraits(.isButton)
    }
}

private struct ModuleTile: View {
    var art: PixelSprite
    var title: String
    var detail: String
    var fill: Color

    private let ink = Color(red: 0.30, green: 0.22, blue: 0.40)

    var body: some View {
        VStack(spacing: 8) {
            art
                .frame(maxWidth: .infinity)
                .frame(height: 84)
            VStack(spacing: 2) {
                Text(title)
                    .font(.custom("PixelifySans-Regular", size: 18, relativeTo: .headline))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(.custom("PixelifySans-Regular", size: 13, relativeTo: .caption))
                    .foregroundStyle(ink.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 150)
        .background(fill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 3))
        .shadow(color: ink.opacity(0.10), radius: 8, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
        .accessibilityAddTraits(.isButton)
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
                        Text("This build has a placeholder Google client ID. To connect your account, the app developer must enable the Calendar API in Google Cloud, create an iOS OAuth client for this app's bundle ID, and add its client ID and callback URL scheme to project.yml. Then regenerate and reinstall the app. You do not need to give the app your Google password.")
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
