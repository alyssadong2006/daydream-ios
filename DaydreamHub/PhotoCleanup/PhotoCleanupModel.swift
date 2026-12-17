import Photos
import PhotosUI
import UIKit

enum PhotoSwipeDecision { case keep, pending }

enum PhotoDeleteOutcome: Equatable {
    case none
    case deleted(Int)
    case cancelled
    case failed(String)
}

/// Drives the swipe review. Holds only a PHFetchResult (lazy) plus identifier sets for decisions.
@MainActor
final class PhotoCleanupModel: NSObject, ObservableObject, PHPhotoLibraryChangeObserver {
    @Published private(set) var status: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published private(set) var currentAsset: PHAsset?
    @Published private(set) var pendingIDs: [String] = []
    @Published private(set) var keptCount = 0
    @Published private(set) var totalCount = 0
    @Published private(set) var outcome: PhotoDeleteOutcome = .none
    @Published private(set) var isDeleting = false

    private var fetchResult: PHFetchResult<PHAsset>?
    private var index = 0
    private var keptIDs = Set<String>()
    private var history: [(id: String, decision: PhotoSwipeDecision)] = []
    private var observing = false

    var canUndo: Bool { !history.isEmpty && !isDeleting }
    var hasAccess: Bool { status == .authorized || status == .limited }
    var reviewedCount: Int { min(totalCount, keptIDs.count + pendingIDs.count) }
    var remainingCount: Int { max(0, totalCount - reviewedCount) }

    deinit { if observing { PHPhotoLibrary.shared().unregisterChangeObserver(self) } }

    func start() {
        status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] newStatus in
                Task { @MainActor in
                    self?.status = newStatus
                    if newStatus == .authorized || newStatus == .limited { self?.beginLibrary() }
                }
            }
        } else if hasAccess {
            beginLibrary()
        }
    }

    private func beginLibrary() {
        if !observing {
            PHPhotoLibrary.shared().register(self)
            observing = true
        }
        reload()
    }

    private func reload() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                        PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        let result = PHAsset.fetchAssets(with: options)
        fetchResult = result
        totalCount = result.count
        index = 0
        history.removeAll()
        advanceToUndecided()
    }

    private func asset(at i: Int) -> PHAsset? {
        guard let r = fetchResult, i >= 0, i < r.count else { return nil }
        return r.object(at: i)
    }

    private func advanceToUndecided() {
        while let a = asset(at: index) {
            if keptIDs.contains(a.localIdentifier) || pendingIDs.contains(a.localIdentifier) {
                index += 1
            } else {
                currentAsset = a
                return
            }
        }
        currentAsset = nil
    }

    func decide(_ decision: PhotoSwipeDecision) {
        guard let a = currentAsset, !isDeleting else { return }
        let id = a.localIdentifier
        switch decision {
        case .keep: keptIDs.insert(id); keptCount = keptIDs.count
        case .pending: pendingIDs.append(id)
        }
        history.append((id, decision))
        outcome = .none
        index += 1
        advanceToUndecided()
    }

    func undo() {
        guard let last = history.popLast() else { return }
        switch last.decision {
        case .keep: keptIDs.remove(last.id); keptCount = keptIDs.count
        case .pending: pendingIDs.removeAll { $0 == last.id }
        }
        // Step back to the undone asset (search backward in case library shifted).
        var i = min(index, max(totalCount - 1, 0))
        while i >= 0 {
            if asset(at: i)?.localIdentifier == last.id { break }
            i -= 1
        }
        index = max(i, 0)
        advanceToUndecided()
    }

    func unmark(_ id: String) {
        pendingIDs.removeAll { $0 == id }
        history.removeAll { $0.id == id }
        index = 0
        advanceToUndecided()
    }

    func clearOutcome() { outcome = .none }

    /// Assets still existing for review list. Vanished identifiers are dropped.
    func pendingAssets() -> [PHAsset] {
        guard !pendingIDs.isEmpty else { return [] }
        let r = PHAsset.fetchAssets(withLocalIdentifiers: pendingIDs, options: nil)
        var map: [String: PHAsset] = [:]
        r.enumerateObjects { a, _, _ in map[a.localIdentifier] = a }
        return pendingIDs.compactMap { map[$0] }
    }

    /// Deletes the marked assets after the UI has obtained explicit confirmation.
    func commitDeletion() {
        let assets = pendingAssets()
        // Drop vanished identifiers silently.
        pendingIDs = assets.map { $0.localIdentifier }
        guard !assets.isEmpty, !isDeleting else { return }
        isDeleting = true
        let ids = Set(pendingIDs)
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(assets as NSArray)
        }, completionHandler: { [weak self] success, error in
            Task { @MainActor in
                guard let self = self else { return }
                self.isDeleting = false
                if success {
                    self.pendingIDs.removeAll { ids.contains($0) }
                    self.history.removeAll { ids.contains($0.id) }
                    self.outcome = .deleted(ids.count)
                    self.reload()
                } else if let ns = error as NSError?, ns.domain == PHPhotosErrorDomain,
                          ns.code == PHPhotosError.userCancelled.rawValue {
                    self.outcome = .cancelled
                } else {
                    self.outcome = .failed(error?.localizedDescription ?? "Unknown error")
                }
            }
        })
    }

    func presentLimitedPicker() {
        guard status == .limited,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              var vc = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let presented = vc.presentedViewController { vc = presented }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: vc)
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in
            self.status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            if self.hasAccess && !self.isDeleting { self.refreshAfterExternalChange() }
        }
    }

    private func refreshAfterExternalChange() {
        let keepHistory = history
        reload()
        history = keepHistory.filter { h in keptIDs.contains(h.id) || pendingIDs.contains(h.id) }
    }
}
