import SwiftUI
import GoogleSignIn

@main
struct DaydreamHubApp: App {
    @StateObject private var birthdays = BirthdayStore()
    @StateObject private var music = MusicLibrary.shared
    @StateObject private var google = GoogleCalendarService()
    @State private var pendingShortcut: HubRoute?

    var body: some Scene {
        WindowGroup {
            DashboardView(birthdays: birthdays, music: music, google: google, deepLink: $pendingShortcut)
                .preferredColorScheme(.light)
                .task { YouTubeImportQueue.shared.attach(music) }
                .onOpenURL { url in
                    if url.scheme?.lowercased() == "daydreamhub", let host = url.host?.lowercased(),
                       let destination = HubRoute(rawValue: host) {
                        pendingShortcut = destination
                    } else {
                        _ = GIDSignIn.sharedInstance.handle(url)
                    }
                }
        }
    }
}
