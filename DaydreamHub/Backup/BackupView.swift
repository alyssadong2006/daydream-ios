import SwiftUI
import UniformTypeIdentifiers

private let backupInk = Color(red: 0.28, green: 0.20, blue: 0.38)

private extension View {
    func backupFont(_ size: CGFloat, _ style: Font.TextStyle = .body) -> some View {
        font(.custom("PixelifySans-Regular", size: size, relativeTo: style))
    }
    func backupPanel(_ fill: Color) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white, lineWidth: 3))
    }
}

struct BackupView: View {
    @ObservedObject var birthdays: BirthdayStore
    @ObservedObject var music: MusicLibrary
    @StateObject private var themes = ThemePackManager.shared

    @State private var includeAudio = true
    @State private var exporting = false
    @State private var exportURL: URL?
    @State private var choosingFile = false
    @State private var staging = false
    @State private var staged: DaydreamBackup.Staged?
    @State private var restoring = false
    @State private var report: DaydreamBackup.RestoreReport?
    @State private var error: String?

    private var audioBytes: Int64 {
        music.backupSnapshot().tracks.reduce(0) { sum, item in
            sum + Int64((try? item.1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    private func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        PixelArt.chest().frame(width: 30, height: 26)
                        Text("Backup & restore").backupFont(26, .title)
                    }
                    Text("Save everything in one file: birthdays, songs and playlists, theme packs, keyboard and widget looks, and your Photos starting point. Keep it in iCloud Drive or on a computer before reinstalling.")
                        .backupFont(15)
                }
                .backupPanel(.white.opacity(0.88))

                exportPanel
                importPanel
                if let error {
                    Text(error).backupFont(14).foregroundStyle(.red).backupPanel(.white.opacity(0.92))
                }
                if let report { reportPanel(report) }

                VStack(alignment: .leading, spacing: 6) {
                    Text("What isn't included").backupFont(17, .headline)
                    Text("• Your Google sign-in (sign in again after restoring).\n• Photos themselves — Daydream only remembers where sorting starts.\n• Placed widgets' Edit Widget choices, which iOS owns.\n\nThe backup isn't encrypted and contains your birthdays' nicknames, so keep it private.")
                        .backupFont(13)
                }
                .backupPanel(Color(red: 0.86, green: 0.96, blue: 0.91))
            }
            .foregroundStyle(backupInk)
            .padding(18)
        }
        .background { PixelWallpaper().ignoresSafeArea() }
        .navigationTitle("Backup")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.item]) { result in
            switch result {
            case .success(let url): stage(url)
            case .failure(let e): error = e.localizedDescription
            }
        }
        .onDisappear { staged?.discard(); staged = nil }
    }

    // MARK: Export

    private var exportPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Export").backupFont(20, .headline)
            Toggle(isOn: $includeAudio) {
                VStack(alignment: .leading) {
                    Text("Include music files").backupFont(15)
                    Text("\(music.tracks.count) songs · \(bytes(audioBytes))").backupFont(12).opacity(0.75)
                }
            }
            .onChange(of: includeAudio) { _, _ in exportURL = nil }
            if !includeAudio {
                Text("Without music files, playlists only restore for songs already on the iPhone.")
                    .backupFont(12).opacity(0.8)
            }
            Button { createBackup() } label: {
                Label(exporting ? "Creating backup…" : "Create backup", systemImage: "archivebox.fill")
                    .backupFont(16).frame(maxWidth: .infinity).padding(11)
                    .background(Color(red: 0.84, green: 0.76, blue: 0.98), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(exporting || restoring)
            if exporting { ProgressView().frame(maxWidth: .infinity) }
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Save or share \(exportURL.lastPathComponent)", systemImage: "square.and.arrow.up")
                        .backupFont(15).frame(maxWidth: .infinity).padding(11)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(backupInk.opacity(0.4), lineWidth: 1.5))
                }
                Text("Choose Save to Files to keep it in iCloud Drive or On My iPhone.").backupFont(12).opacity(0.8)
            }
        }
        .backupPanel(Color(red: 0.93, green: 0.89, blue: 1))
    }

    private func createBackup() {
        error = nil; report = nil; exportURL = nil; exporting = true
        let input: DaydreamBackup.ExportInput
        do {
            input = try DaydreamBackup.gatherInput(birthdays: birthdays, music: music, themes: themes, includeAudio: includeAudio)
        } catch {
            self.error = "Couldn't prepare the backup: \(error.localizedDescription)"; exporting = false; return
        }
        Task {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("DaydreamExport", isDirectory: true)
            let url = dir.appendingPathComponent(DaydreamBackup.exportFileName())
            do {
                try await Task.detached(priority: .userInitiated) {
                    try? FileManager.default.removeItem(at: dir)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    try DaydreamBackup.write(input, to: url)
                }.value
                exportURL = url
            } catch {
                try? FileManager.default.removeItem(at: url)
                self.error = "Couldn't create the backup: \(error.localizedDescription)"
            }
            exporting = false
        }
    }

    // MARK: Import

    private var importPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Restore").backupFont(20, .headline)
            if let staged {
                stagedSummary(staged)
            } else {
                Text("Pick a .daydream backup. Daydream checks the whole file and shows what's inside before changing anything.")
                    .backupFont(14)
                Button { error = nil; report = nil; choosingFile = true } label: {
                    Label(staging ? "Checking backup…" : "Choose backup file", systemImage: "folder")
                        .backupFont(16).frame(maxWidth: .infinity).padding(11)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(backupInk.opacity(0.4), lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .disabled(staging || exporting)
                if staging { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .backupPanel(Color(red: 1, green: 0.93, blue: 0.95))
    }

    private func stagedSummary(_ s: DaydreamBackup.Staged) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Backup from \(s.manifest.exportedAt.formatted(date: .abbreviated, time: .shortened))").backupFont(15)
            Text("• \(s.manifest.birthdays) birthdays\n• \(s.tracks.count) songs\(s.manifest.includesAudio ? "" : " (no music files)")\n• \(s.playlists.count) playlists\n• \((s.themes?.custom.count) ?? 0) custom theme packs\n• Keyboard and widget looks\(s.keyboardFontFile != nil ? ", custom font" : "")\(s.hasKeyboardPhoto ? ", keyboard photo" : "")")
                .backupFont(14)
            Text("Restoring adds birthdays, songs, playlists and theme packs without deleting anything here (existing items are kept). It replaces your current keyboard look, Widget Studio colors and Photos starting point.")
                .backupFont(12).opacity(0.85)
            HStack {
                Button(role: .cancel) { s.discard(); staged = nil } label: {
                    Text("Cancel").backupFont(15).frame(maxWidth: .infinity).padding(10)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                }
                Button { restore(s) } label: {
                    Text(restoring ? "Restoring…" : "Restore").backupFont(15).frame(maxWidth: .infinity).padding(10)
                        .background(Color(red: 0.84, green: 0.76, blue: 0.98), in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .buttonStyle(.plain)
            .disabled(restoring)
            if restoring { ProgressView().frame(maxWidth: .infinity) }
        }
    }

    private func stage(_ url: URL) {
        staging = true
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) { () throws -> DaydreamBackup.Staged in
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    var coordinatorError: NSError?
                    var outcome: Result<DaydreamBackup.Staged, Error> = .failure(BackupArchive.ArchiveError.notABackup)
                    // Coordinated read downloads iCloud Drive files that aren't on the device yet.
                    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinatorError) { readURL in
                        outcome = Result { try DaydreamBackup.stage(readURL) }
                    }
                    if let coordinatorError { throw coordinatorError }
                    return try outcome.get()
                }.value
                staged = result
            } catch {
                self.error = error.localizedDescription
            }
            staging = false
        }
    }

    private func restore(_ s: DaydreamBackup.Staged) {
        restoring = true
        Task {
            report = await DaydreamBackup.restore(s, birthdays: birthdays, music: music, themes: themes)
            staged = nil
            restoring = false
        }
    }

    private func reportPanel(_ r: DaydreamBackup.RestoreReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(r.problems.isEmpty ? "Restore complete" : "Restored with some problems").backupFont(18, .headline)
            ForEach(r.lines, id: \.self) { Text($0).backupFont(13) }
            ForEach(r.problems, id: \.self) { Text($0).backupFont(13).foregroundStyle(.red) }
            Text("Switch keyboards and back to reload Daydream Keyboard. Widgets refresh shortly.").backupFont(12).opacity(0.8)
        }
        .backupPanel(Color(red: 1, green: 0.97, blue: 0.86))
    }
}
