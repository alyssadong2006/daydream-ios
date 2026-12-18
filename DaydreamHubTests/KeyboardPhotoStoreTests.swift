import XCTest
import UIKit
@testable import DaydreamHub

final class KeyboardPhotoStoreTests: XCTestCase {
    func testPhotoPreviewUsesLocalStorageWithoutAppGroup() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("keyboard-photo-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let backup = directory.appendingPathComponent("keyboard-background.jpg")
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 24)).image { context in
            UIColor.systemPink.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
        }
        let data = try XCTUnwrap(photo.pngData())

        let saved = try KeyboardPhotoStore.save(data, backup: backup, sharedURL: nil)
        XCTAssertEqual(saved.size.width / saved.size.height, 4.0 / 3.0, accuracy: 0.01)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.path))
        let restored = try XCTUnwrap(KeyboardPhotoStore.load(sharedURL: nil, backupURL: backup))
        XCTAssertEqual(restored.size, saved.size)
    }
}
