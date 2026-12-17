import AppIntents

enum MusicWidgetAction: String, AppEnum {
    case toggle, next, previous

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Music Action")
    static var caseDisplayRepresentations: [MusicWidgetAction: DisplayRepresentation] = [
        .toggle: "Play/Pause", .next: "Next", .previous: "Previous"
    ]
}

enum MusicWidgetControlError: Error, CustomLocalizedStringResourceConvertible {
    case unavailableInWidgetProcess
    var localizedStringResource: LocalizedStringResource {
        "Music controls must run in the Daydream app process."
    }
}

/// AudioPlaybackIntent runs in the app process, so the main-app build performs the real work.
struct MusicWidgetControlIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Control Music"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Action") var action: MusicWidgetAction

    init() { self.action = .toggle }
    init(action: MusicWidgetAction) { self.action = action }

    #if DAYDREAM_MAIN_APP
    @MainActor
    func perform() async throws -> some IntentResult {
        MusicLibrary.shared.controlFromWidget(action)
        return .result()
    }
    #else
    func perform() async throws -> some IntentResult {
        if true { throw MusicWidgetControlError.unavailableInWidgetProcess }
        return .result()
    }
    #endif
}
