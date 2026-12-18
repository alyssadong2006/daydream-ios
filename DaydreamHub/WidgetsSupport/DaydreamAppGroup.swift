import Foundation

/// iloader appends the signing team to the app's bundle ID and provisions
/// "group.<signed app bundle ID>" for the app and its extensions. Xcode builds
/// use the unmodified bundle ID and the App Group in the target entitlements.
enum DaydreamAppGroup {
    static func identifier(for bundleID: String) -> String {
        let appID: String
        if bundleID.hasSuffix(".Keyboard") {
            appID = String(bundleID.dropLast(".Keyboard".count))
        } else if bundleID.hasSuffix(".Widget") {
            appID = String(bundleID.dropLast(".Widget".count))
        } else {
            appID = bundleID
        }
        return "group.\(appID)"
    }

    static var identifier: String {
        identifier(for: Bundle.main.bundleIdentifier ?? "com.alyssa.DaydreamHub")
    }
}
