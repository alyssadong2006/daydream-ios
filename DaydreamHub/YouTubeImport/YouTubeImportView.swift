import SwiftUI

struct YouTubeImportView: View {
    @ObservedObject var library: MusicLibrary
    @StateObject private var importer = YouTubeAudioImporter()
    @State private var link = ""
    @State private var task: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Video link") {
                    TextField("https://www.youtube.com/watch?v=…", text: $link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel("YouTube video link")
                    Button("Import audio to My Music") {
                        task = Task { await importer.importVideo(link, into: library) }
                    }
                    .disabled(link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || importer.isImporting)
                }
                if importer.isImporting {
                    Section {
                        ProgressView(importer.status)
                        Button("Cancel import", role: .destructive) { task?.cancel() }
                    }
                } else if !importer.status.isEmpty {
                    Section { Text(importer.status) }
                }
                Section {
                    Text("This imports a locally playable M4A audio stream when one is available. No conversion server is used, and the music plays offline afterward. Keep this screen open while downloading. Some videos cannot be imported, and the extractor may stop working if YouTube changes its service. Only import audio you have permission to download and use.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Import YouTube Audio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.disabled(importer.isImporting)
                }
            }
            .interactiveDismissDisabled(importer.isImporting)
            .alert("Could not import audio", isPresented: Binding(get: { importer.errorMessage != nil }, set: { if !$0 { importer.errorMessage = nil } })) {
                Button("OK", role: .cancel) { importer.errorMessage = nil }
            } message: { Text(importer.errorMessage ?? "") }
        }
    }
}
