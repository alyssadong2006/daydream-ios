import AppIntents
import WidgetKit

enum LauncherDestination: String, AppEnum {
    case birthdays, music, photos, keyboard
    // Keep the raw value for widgets previously configured for the removed Icons screen.
    case widgetStudio = "appearance"

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Shortcut")
    static var caseDisplayRepresentations: [LauncherDestination: DisplayRepresentation] = [
        .birthdays: "Birthdays", .music: "Music", .photos: "Photos",
        .widgetStudio: "Widget Studio", .keyboard: "Keyboard"
    ]

    var title: String {
        switch self {
        case .birthdays: return "Birthdays"
        case .music: return "Music"
        case .photos: return "Photos"
        case .widgetStudio: return "Widget Studio"
        case .keyboard: return "Keyboard"
        }
    }
    var symbol: String {
        switch self {
        case .birthdays: return "gift.fill"
        case .music: return "music.note"
        case .photos: return "photo.fill"
        case .widgetStudio: return "square.grid.2x2.fill"
        case .keyboard: return "keyboard.fill"
        }
    }
    var url: URL { URL(string: "daydreamhub://\(rawValue)")! }
}

enum LauncherTheme: String, AppEnum {
    case pink, mint, lavender, butter, sky, peach, midnight, cream, personal

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Theme")
    static var caseDisplayRepresentations: [LauncherTheme: DisplayRepresentation] = [
        .pink: "Pastel Pink", .mint: "Mint", .lavender: "Lavender", .butter: "Butter",
        .sky: "Cloudy Sky", .peach: "Peach", .midnight: "Midnight", .cream: "Vanilla",
        .personal: "Personal Colors"
    ]
}

enum LauncherPattern: String, AppEnum {
    case stars, garden, checker, confetti, plain
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Pattern")
    static var caseDisplayRepresentations: [LauncherPattern: DisplayRepresentation] = [
        .stars: "Stars & Clouds", .garden: "Castle Garden", .checker: "Pixel Checks",
        .confetti: "Confetti", .plain: "Plain"
    ]
}

enum LauncherFrame: String, AppEnum {
    case sticker, pixel, double, soft
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Frame")
    static var caseDisplayRepresentations: [LauncherFrame: DisplayRepresentation] = [
        .sticker: "Sticker", .pixel: "Pixel Border", .double: "Double Border", .soft: "Soft"
    ]
}

enum LauncherIconStyle: String, AppEnum {
    case pixel, symbols

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Icon Style")
    static var caseDisplayRepresentations: [LauncherIconStyle: DisplayRepresentation] = [
        .pixel: "Pixel Art", .symbols: "Simple Symbols"
    ]
}

enum LauncherTileShape: String, AppEnum {
    case rounded, square

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Tile Shape")
    static var caseDisplayRepresentations: [LauncherTileShape: DisplayRepresentation] = [
        .rounded: "Rounded", .square: "Pixel Square"
    ]
}

struct LauncherIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Quick Launcher"
    static var description = IntentDescription("Choose shortcuts and a theme.")

    @Parameter(title: "Main Shortcut", default: .birthdays)
    var primary: LauncherDestination

    @Parameter(title: "Tile 2", default: .music)
    var second: LauncherDestination

    @Parameter(title: "Tile 3", default: .photos)
    var third: LauncherDestination

    @Parameter(title: "Tile 4", default: .widgetStudio)
    var fourth: LauncherDestination

    @Parameter(title: "Tile 5", default: .keyboard)
    var fifth: LauncherDestination

    @Parameter(title: "Theme", default: .pink)
    var theme: LauncherTheme

    @Parameter(title: "Icon Style", default: .pixel)
    var iconStyle: LauncherIconStyle

    @Parameter(title: "Tile Shape", default: .rounded)
    var tileShape: LauncherTileShape

    @Parameter(title: "Show Labels", default: true)
    var showLabels: Bool

    @Parameter(title: "Background Pattern", default: .stars)
    var pattern: LauncherPattern

    @Parameter(title: "Frame Style", default: .sticker)
    var frameStyle: LauncherFrame
}
