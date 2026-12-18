import XCTest
@testable import DaydreamHub

final class DaydreamAppGroupTests: XCTestCase {
    func testXcodeBundleIDsUseRegisteredAppGroup() {
        XCTAssertEqual(DaydreamAppGroup.identifier(for: "com.alyssa.DaydreamHub"), "group.com.alyssa.DaydreamHub")
        XCTAssertEqual(DaydreamAppGroup.identifier(for: "com.alyssa.DaydreamHub.Keyboard"), "group.com.alyssa.DaydreamHub")
        XCTAssertEqual(DaydreamAppGroup.identifier(for: "com.alyssa.DaydreamHub.Widget"), "group.com.alyssa.DaydreamHub")
    }

    func testIloaderSignedIDsShareTheSameProvisionedAppGroup() {
        let signedID = "com.alyssa.DaydreamHub.TEAM123456"
        XCTAssertEqual(DaydreamAppGroup.identifier(for: signedID), "group.\(signedID)")
        XCTAssertEqual(DaydreamAppGroup.identifier(for: signedID + ".Keyboard"), "group.\(signedID)")
        XCTAssertEqual(DaydreamAppGroup.identifier(for: signedID + ".Widget"), "group.\(signedID)")
    }
}
