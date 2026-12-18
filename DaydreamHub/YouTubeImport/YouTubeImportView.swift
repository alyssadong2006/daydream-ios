import SwiftUI

struct YouTubeImportView: View {
    @ObservedObject var library: MusicLibrary
    @ObservedObject private var queue = YouTubeImportQueue.shared
    @State private var link = ""
    @State private var message: String?
    @Environment(\.dismiss) private var dismiss

    private func addLink() {
        switch queue.add(link) {
        case .added: link = ""; message = "Added to the queue. Paste another link anytime."
        case .invalid: message = YouTubeAudioImporter.ImportError.invalidURL.localizedDescription
        case .duplicate: message = "That link is already in the queue."
        case .full: message = "The queue is full. Wait for some downloads to finish."
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Video link") {
                    TextField("https://www.youtube.com/watch?v=…", text: $link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(addLink)
                        .accessibilityLabel("YouTube video link")
                    HStack {
                        Button("Add to queue", action: addLink)
                            .disabled(link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Spacer()
                        if UIPasteboard.general.hasStrings {
                            Button("Paste") { link = UIPasteboard.general.string ?? ""; addLink() }
                        }
                    }
                    if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }
                if !queue.items.isEmpty {
                    Section {
                        ForEach(queue.items) { item in row(item) }
                    } header: {
                        HStack {
                            Text("Queue · \(queue.pendingCount) left")
                            Spacer()
                            if queue.items.contains(where: { $0.state.isFinished }) {
                                Button("Clear finished") { queue.clearFinished() }.font(.footnote)
                            }
                        }
                    }
                }
                Section {
                    Text("Downloads run one at a time and keep going after you close this screen. They continue while Daydream is open or playing music; if iOS pauses the app, unfinished links stay queued and resume next time. Silent endings are trimmed automatically. No conversion server is used, and some videos can't be imported. Only import audio you have permission to download and use.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Import YouTube Audio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }

    @ViewBuilder private func row(_ item: YouTubeImportQueue.Item) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title ?? item.link).lineLimit(1).font(.subheadline)
            switch item.state {
            case .waiting: Text("Waiting…").font(.caption).foregroundStyle(.secondary)
            case .finding: Text("Finding audio…").font(.caption).foregroundStyle(.secondary)
            case .downloading(let p):
                ProgressView(value: p) { Text("Downloading \(Int(p * 100))%").font(.caption) }
            case .adding: Text("Adding to My Music…").font(.caption).foregroundStyle(.secondary)
            case .done: Label("Added", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.green)
            case .cancelled: Text("Cancelled").font(.caption).foregroundStyle(.secondary)
            case .failed(let why): Text(why).font(.caption).foregroundStyle(.red).lineLimit(2)
            }
        }
        .swipeActions {
            if item.state.isFinished {
                if item.state != .done { Button("Retry") { queue.retry(item.id) }.tint(.blue) }
            } else {
                Button("Cancel", role: .destructive) { queue.cancel(item.id) }
            }
        }
    }
}
