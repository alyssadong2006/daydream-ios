import SwiftUI
import UniformTypeIdentifiers

struct MusicView: View {
    @ObservedObject var library: MusicLibrary
    @State private var showImporter = false
    @State private var showYouTubeImporter = false
    @State private var section = 0   // 0 = Songs, 1 = Playlists
    @State private var newPlaylistName = ""
    @State private var showNewPlaylist = false
    @State private var addToPlaylistTrack: MusicTrack?
    @State private var renamingTrack: MusicTrack?
    @State private var renameText = ""
    @State private var notice: String?
    @State private var fixingSilence = false
    @State private var selectedPlaylistID: UUID?
    @ObservedObject private var downloads = YouTubeImportQueue.shared

    // Split into small pieces: older Xcode versions (like the GitHub build machine's)
    // time out type-checking one long modifier chain.
    var body: some View {
        withDialogs(withToolbar(content))
    }

    private var content: some View {
        VStack(spacing: 0) {
            Picker("", selection: $section) {
                Text("Songs").tag(0); Text("Playlists").tag(1)
            }.pickerStyle(.segmented).padding(.horizontal).padding(.vertical, 6)
            if section == 1 { playlistList }
            else if library.tracks.isEmpty { empty } else { list }
            if library.currentTrack != nil { player }
        }
        .navigationTitle("Music")
        .navigationDestination(item: $selectedPlaylistID) { playlistID in
            PlaylistDetailView(library: library, playlistID: playlistID)
        }
        .background { PixelWallpaper().ignoresSafeArea() }
        .tint(Color(red: 0.49, green: 0.33, blue: 0.67))
    }

    private var downloadsLabel: String {
        downloads.pendingCount > 0 ? "YouTube imports, \(downloads.pendingCount) downloading" : "Import YouTube audio"
    }

    private var youTubeButton: some View {
        Button { showYouTubeImporter = true } label: {
            Image(systemName: "link")
                .overlay(alignment: .topTrailing) {
                    if downloads.pendingCount > 0 {
                        Text(String(downloads.pendingCount)).font(.caption2.bold()).foregroundStyle(.white)
                            .padding(3).background(Color.accentColor, in: Circle()).offset(x: 9, y: -8)
                    }
                }
        }
        .accessibilityLabel(downloadsLabel)
    }

    private var moreMenu: some View {
        Menu {
            Button { fixAllSilence() } label: { Label("Fix silent endings", systemImage: "waveform.badge.minus") }
                .disabled(fixingSilence || library.tracks.isEmpty)
        } label: { Image(systemName: "ellipsis.circle") }
        .accessibilityLabel("More music options")
    }

    private func withToolbar<V: View>(_ view: V) -> some View {
        view.toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                youTubeButton
                Button { showImporter = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Import audio files")
                moreMenu
            }
        }
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renamingTrack != nil }, set: { if !$0 { renamingTrack = nil } })
    }
    private var noticeBinding: Binding<Bool> {
        Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })
    }
    private var playlistPickerBinding: Binding<Bool> {
        Binding(get: { addToPlaylistTrack != nil }, set: { if !$0 { addToPlaylistTrack = nil } })
    }
    private var errorBinding: Binding<Bool> {
        Binding(get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })
    }

    private func withDialogs<V: View>(_ view: V) -> some View {
        withPlaylistDialogs(withSongDialogs(view))
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                Task { await library.importFiles(result) }
            }
            .sheet(isPresented: $showYouTubeImporter) { YouTubeImportView(library: library) }
    }

    private func withSongDialogs<V: View>(_ view: V) -> some View {
        view
            .alert("Rename Song", isPresented: renameBinding) {
                TextField("Song name", text: $renameText)
                Button("Save") { if let t = renamingTrack { library.rename(t.id, to: renameText) } }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Music", isPresented: noticeBinding) {
                Button("OK", role: .cancel) {}
            } message: { Text(notice ?? "") }
            .alert("Music", isPresented: errorBinding) {
                Button("OK", role: .cancel) {}
            } message: { Text(library.errorMessage ?? "") }
    }

    private func withPlaylistDialogs<V: View>(_ view: V) -> some View {
        view
            .alert("New Playlist", isPresented: $showNewPlaylist) {
                TextField("Name", text: $newPlaylistName)
                Button("Create") { library.createPlaylist(name: newPlaylistName); newPlaylistName = "" }
                Button("Cancel", role: .cancel) { newPlaylistName = "" }
            }
            .confirmationDialog("Add to Playlist", isPresented: playlistPickerBinding, titleVisibility: .visible) {
                ForEach(library.playlists) { p in
                    Button(p.name) { if let t = addToPlaylistTrack { library.addTracks([t.id], to: p.id) } }
                }
                Button("New Playlist…") { showNewPlaylist = true }
                Button("Cancel", role: .cancel) {}
            }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            PixelArt.music().frame(width: 96, height: 96)
            Text("No music yet").font(MusicTheme.font(22, .title3)).foregroundStyle(MusicTheme.ink)
            Text("Import audio files from the Files app. They're copied into the app and play offline.")
                .font(MusicTheme.font(15, .subheadline)).foregroundStyle(MusicTheme.ink.opacity(0.8)).multilineTextAlignment(.center)
            Button("Import Files") { showImporter = true }.buttonStyle(.borderedProminent)
        }
        .padding(24)
        .musicCard()
        .padding(.horizontal, 24)
        .frame(maxHeight: .infinity)
    }

    private var list: some View {
        List {
            if downloads.pendingCount > 0 {
                Button { showYouTubeImporter = true } label: {
                    Label("Downloading \(downloads.pendingCount) from YouTube…", systemImage: "arrow.down.circle")
                        .font(MusicTheme.font(14, .subheadline)).foregroundStyle(MusicTheme.ink.opacity(0.85))
                }
                .listRowBackground(MusicTheme.fill.opacity(0.88))
            }
            ForEach(library.tracks) { t in
                Button { library.play(t) } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).font(MusicTheme.font(16, .body)).lineLimit(1)
                                .foregroundStyle(t.id == library.currentTrackID ? Color.accentColor : MusicTheme.ink)
                            if let a = t.artist {
                                Text(a).font(MusicTheme.font(12, .caption)).lineLimit(1).foregroundStyle(MusicTheme.ink.opacity(0.75))
                            }
                        }
                        Spacer(minLength: 4)
                        if t.id == library.currentTrackID {
                            Image(systemName: library.isPlaying ? "speaker.wave.2.fill" : "speaker.fill").foregroundStyle(Color.accentColor)
                        }
                        if t.duration > 0 { Text(fmt(t.duration)).font(.caption).monospacedDigit().foregroundStyle(MusicTheme.ink.opacity(0.75)) }
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(MusicTheme.fill.opacity(0.88))
                .listRowSeparatorTint(MusicTheme.ink.opacity(0.18))
                .contextMenu { songMenu(t) }
                .swipeActions(edge: .leading) {
                    Button { addToPlaylistTrack = t } label: { Label("Playlist", systemImage: "text.badge.plus") }
                }
            }
            .onDelete { idx in idx.map { library.tracks[$0] }.forEach(library.delete) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 40)
    }

    @ViewBuilder private func songMenu(_ t: MusicTrack) -> some View {
        Button { renameText = t.title; renamingTrack = t } label: { Label("Rename", systemImage: "pencil") }
        Button { addToPlaylistTrack = t } label: { Label("Add to Playlist", systemImage: "text.badge.plus") }
        Button {
            Task {
                do {
                    let removed = try await library.removeSilentEnding(t.id)
                    notice = removed > 0 ? "Removed \(fmt(removed)) of silence from “\(t.title)”." : "“\(t.title)” has no long silent ending."
                } catch { notice = error.localizedDescription }
            }
        } label: { Label("Remove silent ending", systemImage: "waveform.badge.minus") }
        Button(role: .destructive) { library.delete(t) } label: { Label("Delete", systemImage: "trash") }
    }

    private func fixAllSilence() {
        fixingSilence = true
        Task {
            let result = await library.removeSilentEndingsFromAll()
            fixingSilence = false
            notice = result.fixed == 0 && result.failed == 0 ? "No songs had a long silent ending."
                : "Shortened \(result.fixed) song\(result.fixed == 1 ? "" : "s")." + (result.failed > 0 ? " \(result.failed) couldn't be checked." : "")
        }
    }

    private var playlistList: some View {
        List {
            Button { showNewPlaylist = true } label: {
                Label("New Playlist", systemImage: "plus").font(MusicTheme.font(16, .body))
                    .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                    .musicCard()
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            if library.playlists.isEmpty {
                Text("No playlists yet. Create one to group your songs.")
                    .font(MusicTheme.font(14, .subheadline)).foregroundStyle(MusicTheme.ink.opacity(0.8))
                    .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            ForEach(library.playlists) { p in
                Button {
                    selectedPlaylistID = p.id
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading) {
                            Text(p.name).font(MusicTheme.font(16, .body)).foregroundStyle(MusicTheme.ink)
                            Text("\(library.tracks(in: p).count) songs").font(MusicTheme.font(12, .caption)).foregroundStyle(MusicTheme.ink.opacity(0.75))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MusicTheme.ink.opacity(0.55))
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .musicCard()
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens playlist")
                .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .onDelete { idx in idx.map { library.playlists[$0].id }.forEach(library.deletePlaylist) }
        }
        .listStyle(.plain)
        .listRowSpacing(0)
        .scrollContentBackground(.hidden)
    }

    private var player: some View {
        VStack(spacing: 8) {
            Text(library.currentTrack?.title ?? "").font(MusicTheme.font(18, .headline)).foregroundStyle(MusicTheme.ink).lineLimit(1)
            if let a = library.currentTrack?.artist { Text(a).font(MusicTheme.font(12, .caption)).foregroundStyle(MusicTheme.ink.opacity(0.75)) }
            ScrubBar(library: library)
            HStack(spacing: 28) {
                Button { library.shuffleEnabled.toggle() } label: {
                    Image(systemName: "shuffle").foregroundStyle(library.shuffleEnabled ? Color.accentColor : MusicTheme.ink.opacity(0.6))
                }.accessibilityLabel("Shuffle")
                Button { library.previous() } label: { Image(systemName: "backward.fill") }
                Button { library.togglePlayPause() } label: {
                    Image(systemName: library.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 44))
                }
                Button { library.next() } label: { Image(systemName: "forward.fill") }
                Button { library.repeatMode = library.repeatMode.next } label: {
                    VStack(spacing: 1) {
                        Image(systemName: library.repeatMode.systemImage)
                        Text(library.repeatMode == .off ? "Off" : library.repeatMode == .all ? "All" : "One")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(library.repeatMode == .off ? MusicTheme.ink.opacity(0.45) : Color.accentColor)
                }.accessibilityLabel("Repeat \(library.repeatMode.rawValue)")
            }.font(.title3)
            if !library.queue.isEmpty {
                Text("Up next: \(library.queue.first?.title ?? "")").font(MusicTheme.font(12, .caption)).foregroundStyle(MusicTheme.ink.opacity(0.75)).lineLimit(1)
            }
        }
        .padding()
        .musicCard()
        .padding(.horizontal, 8).padding(.bottom, 4)
    }

    private func fmt(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "0:00" }
        let t = Int(s); return String(format: "%d:%02d", t / 60, t % 60)
    }
}

/// Progress bar with its own identity so frequent time updates can't swallow the
/// "drag ended" event; a watchdog finishes a seek if iOS never delivers it.
private struct ScrubBar: View {
    @ObservedObject var library: MusicLibrary
    @State private var dragging = false
    @State private var dragValue: Double = 0
    @State private var lastChange = Date.distantPast

    private var shown: Double { dragging ? dragValue : library.currentTime }

    private func commit() {
        guard dragging else { return }
        dragging = false
        library.seek(to: dragValue)
    }

    var body: some View {
        VStack(spacing: 4) {
            Slider(value: Binding(get: { shown },
                                  set: { value in
                                      if !dragging { dragging = true }
                                      dragValue = value
                                      lastChange = Date()
                                  }),
                   in: 0...max(library.duration, 1)) { editing in
                if editing {
                    if !dragging { dragValue = library.currentTime }
                    dragging = true
                    lastChange = Date()
                } else {
                    commit()
                }
            }
            HStack {
                Text(MusicTime.format(shown))
                Spacer()
                Text(MusicTime.format(library.duration))
            }
            .font(.caption2).monospacedDigit().foregroundStyle(MusicTheme.ink.opacity(0.75))
        }
        // Safety net: if the release is lost, finish the seek after a short pause.
        .task(id: lastChange) {
            guard dragging else { return }
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled, dragging, Date().timeIntervalSince(lastChange) >= 1.1 { commit() }
        }
        .onChange(of: library.currentTrackID) { _, _ in dragging = false }
        .accessibilityElement(children: .combine)
    }
}

enum MusicTime {
    static func format(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "0:00" }
        let t = Int(s); return String(format: "%d:%02d", t / 60, t % 60)
    }
}

struct PlaylistDetailView: View {
    @ObservedObject var library: MusicLibrary
    let playlistID: UUID
    @State private var renaming = false
    @State private var name = ""
    @State private var picking = false

    private var playlist: MusicPlaylist? { library.playlists.first { $0.id == playlistID } }

    var body: some View {
        Group {
            if let p = playlist {
                List {
                    ForEach(library.tracks(in: p)) { t in
                        Button { library.play(playlist: p.id, startingAt: t) } label: {
                            HStack {
                                Text(t.title).font(MusicTheme.font(16, .body)).lineLimit(1)
                                    .foregroundStyle(t.id == library.currentTrackID ? Color.accentColor : MusicTheme.ink)
                                Spacer()
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(MusicTheme.fill.opacity(0.88))
                        .listRowSeparatorTint(MusicTheme.ink.opacity(0.18))
                    }
                    .onDelete { library.removeTracks(at: $0, from: p.id) }   // removes from playlist only
                    .onMove { library.moveTracks(in: p.id, from: $0, to: $1) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background { PixelWallpaper().ignoresSafeArea() }
                .tint(Color(red: 0.49, green: 0.33, blue: 0.67))
                .navigationTitle(p.name)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button { library.play(playlist: p.id) } label: { Image(systemName: "play.fill") }
                            .accessibilityLabel("Play playlist")
                        Button { picking = true } label: { Image(systemName: "plus") }
                            .accessibilityLabel("Add songs")
                        Button { name = p.name; renaming = true } label: { Image(systemName: "pencil") }
                            .accessibilityLabel("Rename")
                        EditButton()
                    }
                }
                .alert("Rename Playlist", isPresented: $renaming) {
                    TextField("Name", text: $name)
                    Button("Save") { library.renamePlaylist(p.id, to: name) }
                    Button("Cancel", role: .cancel) {}
                }
                .sheet(isPresented: $picking) {
                    NavigationStack {
                        List(library.tracks.filter { !p.trackIDs.contains($0.id) }) { t in
                            Button { library.addTracks([t.id], to: p.id) } label: {
                                Text(t.title).font(MusicTheme.font(16, .body)).foregroundStyle(MusicTheme.ink)
                            }
                            .listRowBackground(MusicTheme.fill.opacity(0.8))
                        }
                        .scrollContentBackground(.hidden)
                        .background { PixelWallpaper().ignoresSafeArea() }
                        .navigationTitle("Add Songs")
                        .toolbar { Button("Done") { picking = false } }
                    }
                }
            } else {
                Text("Playlist deleted").font(MusicTheme.font(16, .body)).foregroundStyle(MusicTheme.ink.opacity(0.8))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { PixelWallpaper().ignoresSafeArea() }
            }
        }
    }
}

private enum MusicTheme {
    static let ink = Color(red: 0.30, green: 0.22, blue: 0.40)
    static let fill = Color(red: 0.93, green: 0.90, blue: 1.0)
    static func font(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("PixelifySans-Regular", size: size, relativeTo: style)
    }
}

private extension View {
    func musicCard() -> some View {
        self.background(MusicTheme.fill.opacity(0.88), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 2.5))
            .shadow(color: MusicTheme.ink.opacity(0.10), radius: 6, y: 3)
    }
}
