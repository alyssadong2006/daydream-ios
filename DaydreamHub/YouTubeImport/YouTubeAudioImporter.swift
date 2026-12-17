import Foundation
import YouTubeKit

/// Uses only on-device stream extraction. No third-party extraction server is contacted.
@MainActor
final class YouTubeAudioImporter: ObservableObject {
    @Published private(set) var isImporting = false
    @Published private(set) var status = ""
    @Published var errorMessage: String?

    enum ImportError: LocalizedError {
        case invalidURL
        case noAudio
        case invalidDownload

        var errorDescription: String? {
            switch self {
            case .invalidURL: "Enter a YouTube video link (youtube.com or youtu.be)."
            case .noAudio: "No locally playable M4A audio stream was available for this video."
            case .invalidDownload: "The audio download was empty or could not be read."
            }
        }
    }

    func importVideo(_ link: String, into library: MusicLibrary) async {
        guard !isImporting else { return }
        isImporting = true
        errorMessage = nil
        defer { isImporting = false }
        do {
            try await performImport(link, into: library)
            status = "Imported to My Music"
        } catch is CancellationError {
            status = "Import cancelled"
        } catch {
            status = "Import failed"
            errorMessage = error.localizedDescription
        }
    }

    static func validatedVideoURL(_ link: String) throws -> URL {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              (host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")),
              url.user == nil, url.password == nil else { throw ImportError.invalidURL }
        return url
    }

    private func performImport(_ link: String, into library: MusicLibrary) async throws {
        let url = try Self.validatedVideoURL(link)
        // Never enable the library's optional remote-server fallback.
        status = "Finding audio on this phone…"
        let video = YouTube(url: url, methods: [.local])
        let streams = try await video.streams
        guard let stream = streams.filterAudioOnly()
            .filter({ $0.fileExtension == .m4a && $0.isNativelyPlayable })
            .highestAudioBitrateStream() else { throw ImportError.noAudio }
        try Task.checkCancellation()
        let metadata = try? await video.metadata
        let suggestedTitle = metadata?.title ?? ""
        let title = suggestedTitle.isEmpty ? "YouTube audio" : suggestedTitle
        try await stream.waitUntilAvailable()
        try Task.checkCancellation()
        status = "Downloading audio… Keep Daydream open until this finishes."
        let (temporaryURL, response) = try await URLSession.shared.download(from: stream.url)
        defer { try? FileManager.default.removeItem(at: temporaryURL) }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let size = try? temporaryURL.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size <= 500_000_000 else { throw ImportError.invalidDownload }
        try Task.checkCancellation()
        // URLSession's temporary download name has no audio extension. Preserve the real
        // container type so AVFoundation can identify it before MusicLibrary copies it.
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("daydream-audio-\(UUID().uuidString).m4a")
        try FileManager.default.moveItem(at: temporaryURL, to: audioURL)
        defer { try? FileManager.default.removeItem(at: audioURL) }
        status = "Adding to My Music…"
        try await library.importDownloadedAudio(from: audioURL, title: title)
    }
}
