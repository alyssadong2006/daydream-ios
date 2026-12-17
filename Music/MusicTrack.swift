import Foundation

struct MusicTrack: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var artist: String?
    var fileName: String      // file inside Documents/Music
    var duration: Double      // seconds, 0 if unknown
    var addedAt: Date
}

enum RepeatMode: String, Codable, CaseIterable {
    case off, one, all
    var next: RepeatMode {
        switch self { case .off: return .all; case .all: return .one; case .one: return .off }
    }
    var systemImage: String { self == .one ? "repeat.1" : "repeat" }
}
