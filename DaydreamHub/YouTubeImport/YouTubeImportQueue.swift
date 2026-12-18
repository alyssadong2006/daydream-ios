import Foundation
import UIKit

/// App-wide queue of YouTube audio imports. Links can be added while others download;
/// they run one at a time so each gets full bandwidth, and keep going after the import
/// screen is closed. Pending links are saved, so they resume if iOS stops the app.
@MainActor
final class YouTubeImportQueue: ObservableObject {
    static let shared = YouTubeImportQueue()

    enum State: Equatable {
        case waiting, finding, downloading(Double), adding, done, failed(String), cancelled
        var isActive: Bool { self == .finding || self == .adding || { if case .downloading = self { return true }; return false }() }
        var isFinished: Bool { self == .done || self == .cancelled || { if case .failed = self { return true }; return false }() }
    }

    struct Item: Identifiable, Equatable {
        let id: UUID
        let link: String
        var title: String?
        var state: State = .waiting
    }

    @Published private(set) var items: [Item] = []
    weak var library: MusicLibrary?
    private var worker: Task<Void, Never>?
    private var running: (id: UUID, task: Task<Void, Never>)?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private let pendingURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("youtube-queue.json")
    static let maxItems = 100

    var pendingCount: Int { items.filter { !$0.state.isFinished }.count }

    init() {
        if let data = try? Data(contentsOf: pendingURL),
           let links = try? JSONDecoder().decode([String].self, from: data) {
            items = links.prefix(Self.maxItems).map { Item(id: UUID(), link: $0) }
        }
    }

    /// Starts processing saved links once the library is available (called at app launch).
    func attach(_ library: MusicLibrary) {
        self.library = library
        startIfNeeded()
    }

    // MARK: Editing the queue

    enum AddResult: Equatable { case added, invalid, duplicate, full }

    @discardableResult
    func add(_ link: String) -> AddResult {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (try? YouTubeAudioImporter.validatedVideoURL(trimmed)) != nil else { return .invalid }
        guard !items.contains(where: { $0.link == trimmed && !$0.state.isFinished }) else { return .duplicate }
        guard pendingCount < Self.maxItems else { return .full }
        items.append(Item(id: UUID(), link: trimmed))
        savePending()
        startIfNeeded()
        return .added
    }

    func cancel(_ id: UUID) {
        if running?.id == id { running?.task.cancel() }
        update(id) { if !$0.state.isFinished { $0.state = .cancelled } }
        savePending()
    }

    func retry(_ id: UUID) {
        update(id) { $0.state = .waiting }
        savePending()
        startIfNeeded()
    }

    func clearFinished() {
        items.removeAll { $0.state.isFinished }
    }

    private func update(_ id: UUID, _ change: (inout Item) -> Void) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[i])
    }

    private func savePending() {
        let links = items.filter { !$0.state.isFinished }.map(\.link)
        if links.isEmpty { try? FileManager.default.removeItem(at: pendingURL) }
        else { try? JSONEncoder().encode(links).write(to: pendingURL, options: .atomic) }
    }

    // MARK: Processing

    private func startIfNeeded() {
        guard worker == nil, library != nil, items.contains(where: { $0.state == .waiting }) else { return }
        beginBackgroundTime()
        worker = Task { [weak self] in
            while let self, let next = self.items.first(where: { $0.state == .waiting }) {
                await self.run(next)
            }
            self?.worker = nil
            self?.endBackgroundTime()
        }
    }

    private func run(_ item: Item) async {
        guard let library else { return }
        let id = item.id
        update(id) { $0.state = .finding }
        let job = Task { @MainActor [weak self] in
            do {
                let result = try await YouTubeAudioImporter.download(item.link) { [weak self] phase in
                    Task { @MainActor in
                        self?.update(id) { entry in
                            guard !entry.state.isFinished else { return }
                            switch phase {
                            case .found(let title): entry.title = title; entry.state = .downloading(0)
                            case .progress(let p): entry.state = .downloading(p)
                            }
                        }
                    }
                }
                defer { try? FileManager.default.removeItem(at: result.file) }
                try Task.checkCancellation()
                self?.update(id) { $0.title = result.title; $0.state = .adding }
                try await library.importDownloadedAudio(from: result.file, title: result.title)
                self?.update(id) { $0.state = .done }
            } catch is CancellationError {
                self?.update(id) { $0.state = .cancelled }
            } catch let error as URLError where error.code == .cancelled {
                self?.update(id) { $0.state = .cancelled }
            } catch let error as URLError where [.networkConnectionLost, .notConnectedToInternet, .timedOut,
                                                 .backgroundSessionWasDisconnected].contains(error.code) {
                // Usually iOS pausing the app or a dropped connection: keep it queued for later.
                self?.update(id) { $0.state = .failed("Connection interrupted. Tap Retry.") }
            } catch {
                self?.update(id) { $0.state = .failed(error.localizedDescription) }
            }
        }
        running = (id, job)
        await job.value
        running = nil
        savePending()
    }

    /// Asks iOS for extra time to finish the current download if Daydream leaves the screen.
    /// Downloads also continue while Daydream is playing music in the background.
    private func beginBackgroundTime() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "YouTube imports") { [weak self] in
            Task { @MainActor in self?.endBackgroundTime() }
        }
    }

    private func endBackgroundTime() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
