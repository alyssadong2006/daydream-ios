import XCTest

final class GoogleConfigurationTests: XCTestCase {
    func testOAuthClientHasMatchingCallbackScheme() throws {
        let info = Bundle.main.infoDictionary ?? [:]
        let id = try XCTUnwrap(info["GIDClientID"] as? String)
        let suffix = ".apps.googleusercontent.com"
        XCTAssertTrue(id.hasSuffix(suffix))
        XCTAssertFalse(id.hasPrefix("REPLACE_"))
        let expectedScheme = "com.googleusercontent.apps." + id.dropLast(suffix.count)
        let types = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains(expectedScheme))
    }
}
