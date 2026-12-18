import Photos
import UIKit

enum PhotoSwipeDecision { case keep, pending }

enum PhotoTimelineFilter {
    /// Inclusive local calendar day; a Calendar date addition handles DST days correctly.
    static func endExclusive(for day: Date, calendar: Calendar = .current) -> Date? {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day))
    }

    static func endExclusiveOfMonth(for day: Date, calendar: Calendar = .current) -> Date? {
        let components = calendar.dateComponents([.year, .month], from: day)
        guard let year = components.year, let month = components.month,
              let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else { return nil }
        return calendar.date(byAdding: .month, value: 1, to: first)
    }
}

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
    @Published private(set) var startDate: Date? = UserDefaults.standard.object(forKey: "photoCleanupStartDate") as? Date
    @Published private(set) var startAssetID: String? = UserDefaults.standard.string(forKey: "photoCleanupStartAssetID")
    @Published private(set) var anchorNotice: String?
    private var startAssetDate: Date? = UserDefaults.standard.object(forKey: "photoCleanupStartAssetDate") as? Date

    private var fetchResult: PHFetchResult<PHAsset>?
    private var index = 0
    private var startIndex = 0
    private var keptIDs = Set<String>()
    private var pendingSet = Set<String>()
    private var history: [(id: String, decision: PhotoSwipeDecision, assetIndex: Int)] = []
    private var observing = false

    var canUndo: Bool { !history.isEmpty && !isDeleting }
    var hasAccess: Bool { status == .authorized || status == .limited }
    // The fetch result can change when the start date changes; only count decisions
    // in the active timeline, not decisions from a different date range.
    var reviewedCount: Int { min(totalCount, max(0, index - startIndex)) }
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

    func setStartDate(_ date: Date?) {
        guard !isDeleting else { return }
        startDate = date.map { Calendar.current.startOfDay(for: $0) }
        startAssetID = nil
        startAssetDate = nil
        anchorNotice = nil
        UserDefaults.standard.removeObject(forKey: "photoCleanupStartAssetID")
        UserDefaults.standard.removeObject(forKey: "photoCleanupStartAssetDate")
        if let startDate { UserDefaults.standard.set(startDate, forKey: "photoCleanupStartDate") }
        else { UserDefaults.standard.removeObject(forKey: "photoCleanupStartDate") }
        reload()
    }

    @discardableResult
    func setStartAsset(_ asset: PHAsset) -> Bool {
        guard !isDeleting, let date = asset.creationDate else { return false }
        startDate = Calendar.current.startOfDay(for: date)
        startAssetID = asset.localIdentifier
        startAssetDate = date
        anchorNotice = nil
        UserDefaults.standard.set(startDate, forKey: "photoCleanupStartDate")
        UserDefaults.standard.set(startAssetID, forKey: "photoCleanupStartAssetID")
        UserDefaults.standard.set(startAssetDate, forKey: "photoCleanupStartAssetDate")
        reload()
        return true
    }

    private func reload() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let media = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        if let startAssetDate {
            options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                media, NSPredicate(format: "creationDate <= %@", startAssetDate as NSDate)
            ])
        } else if let startDate, let nextDay = PhotoTimelineFilter.endExclusive(for: startDate) {
            options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                media, NSPredicate(format: "creationDate < %@", nextDay as NSDate)
            ])
        } else {
            options.predicate = media
        }
        let result = PHAsset.fetchAssets(with: options)
        fetchResult = result
        startIndex = 0
        if let startAssetID {
            // Filtering by the exact creation time leaves only ties to inspect.
            var found = false
            for i in 0..<result.count {
                let asset = result.object(at: i)
                if asset.localIdentifier == startAssetID { startIndex = i; found = true; break }
                if let date = asset.creationDate, let startAssetDate, date < startAssetDate { break }
            }
            if !found {
                self.startAssetID = nil
                UserDefaults.standard.removeObject(forKey: "photoCleanupStartAssetID")
                anchorNotice = "The starting photo is no longer accessible. Continuing from its saved date; choose another photo if needed."
            }
        }
        totalCount = max(0, result.count - startIndex)
        index = startIndex
        history.removeAll()
        advanceToUndecided()
    }

    private func asset(at i: Int) -> PHAsset? {
        guard let r = fetchResult, i >= 0, i < r.count else { return nil }
        return r.object(at: i)
    }

    private func advanceToUndecided() {
        while let a = asset(at: index) {
            if keptIDs.contains(a.localIdentifier) || pendingSet.contains(a.localIdentifier) {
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
        case .pending: pendingIDs.append(id); pendingSet.insert(id)
        }
        history.append((id, decision, index))
        outcome = .none
        index += 1
        advanceToUndecided()
    }

    func undo() {
        guard let last = history.popLast() else { return }
        switch last.decision {
        case .keep: keptIDs.remove(last.id); keptCount = keptIDs.count
        case .pending: pendingIDs.removeAll { $0 == last.id }; pendingSet.remove(last.id)
        }
        // The current card may have jumped to an earlier unmarked photo.
        index = asset(at: last.assetIndex)?.localIdentifier == last.id ? last.assetIndex : startIndex
        advanceToUndecided()
    }

    func unmark(_ id: String) {
        guard !isDeleting else { return }
        pendingIDs.removeAll { $0 == id }
        pendingSet.remove(id)
        history.removeAll { $0.id == id }
        index = startIndex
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
        pendingSet = Set(pendingIDs)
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
                    self.pendingSet.subtract(ids)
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
            guard self.hasAccess, !self.isDeleting else { return }
            if let result = self.fetchResult, changeInstance.changeDetails(for: result) == nil { return }
            self.refreshAfterExternalChange()
        }
    }

    private func refreshAfterExternalChange() {
        let previousID = currentAsset?.localIdentifier
        reload() // old undo offsets are invalid after Photos reorders its fetch result
        guard let previousID,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [previousID], options: nil).firstObject,
              let result = fetchResult else { return }
        let position = result.index(of: asset)
        guard position != NSNotFound, position >= startIndex else { return }
        index = position
        advanceToUndecided()
    }
}
