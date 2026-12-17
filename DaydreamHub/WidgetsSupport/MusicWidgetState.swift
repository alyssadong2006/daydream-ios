import Foundation

struct MusicWidgetState: Codable, Equatable {
    static let suiteName = "group.com.alyssa.DaydreamHub"
    static let key = "musicWidgetState"
    static let staleInterval: TimeInterval = 3600
    static let widgetKind = "DaydreamMusic"

    var title: String
    var artist: String?
    var isPlaying: Bool
    var hasTracks: Bool
    var savedAt: Date

    static let empty = MusicWidgetState(title: "No music yet", artist: nil, isPlaying: false, hasTracks: false, savedAt: .distantPast)

    static func read() -> MusicWidgetState {
        guard let data = UserDefaults(suiteName: suiteName)?.data(forKey: key),
              let state = try? JSONDecoder().decode(MusicWidgetState.self, from: data) else { return .empty }
        // Snapshot may be stale if the app was force-quit; don't claim live playback.
        if state.isPlaying, Date().timeIntervalSince(state.savedAt) > staleInterval {
            var stale = state
            stale.isPlaying = false
            return stale
        }
        return state
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: Self.suiteName)?.set(data, forKey: Self.key)
    }
}
