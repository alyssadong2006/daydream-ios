import SwiftUI
import Photos
import AVKit

struct PhotoCleanupView: View {
    @StateObject private var model = PhotoCleanupModel()
    @State private var showReview = false
    @State private var showStartDate = false
    @State private var showPhotoGallery = false
    @State private var selectedStartDate = Date()

    var body: some View {
        Group {
            switch model.status {
            case .authorized, .limited: content
            case .notDetermined:
                ProgressView("Requesting access…")
            default: deniedView
            }
        }
        .navigationTitle("Photo Cleanup")
        .background { PixelWallpaper().ignoresSafeArea() }
        .tint(Color(red: 0.22, green: 0.50, blue: 0.64))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.hasAccess {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showReview = true } label: {
                        Text("Review (\(model.pendingIDs.count))")
                    }
                    .disabled(model.pendingIDs.isEmpty)
                }
            }
        }
        .sheet(isPresented: $showReview) {
            NavigationStack { PhotoReviewView(model: model) }
        }
        .sheet(isPresented: $showPhotoGallery) {
            NavigationStack {
                PhotoStartGalleryView { asset in _ = model.setStartAsset(asset) }
            }
        }
        .sheet(isPresented: $showStartDate) {
            NavigationStack {
                Form {
                    DatePicker("Start from", selection: $selectedStartDate,
                               in: (Calendar.current.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? .distantPast)...Date(),
                               displayedComponents: .date)
                    Text("Show photos and videos from this day, then move backward to older items. Your marked items stay in Review.")
                        .font(.footnote)
                }
                .navigationTitle("Start from date")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Cancel") { showStartDate = false } }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Start here") {
                            model.setStartDate(selectedStartDate)
                            showStartDate = false
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
        .onAppear { model.start() }
    }

    private var deniedView: some View {
        VStack(spacing: 12) {
            PixelArt.photos().frame(width: 88, height: 88)
            Text(model.status == .restricted ? "Photo access is restricted on this device."
                 : "Photo access is denied. Enable it in Settings to review photos.")
                .font(PhotoTheme.font(16, .body)).foregroundStyle(PhotoTheme.ink)
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }.buttonStyle(.borderedProminent)
        }
        .padding(24).photoCard().padding(.horizontal, 24)
    }

    private var content: some View {
        let startPhotoLabel = model.startAssetID == nil ? "Choose starting photo" : "Change starting photo"
        return VStack(spacing: 12) {
            if model.status == .limited {
                HStack {
                    Text("Limited access: only selected items are shown.").font(PhotoTheme.font(13, .footnote)).foregroundStyle(PhotoTheme.ink)
                    Spacer()
                    Button("Manage") { model.presentLimitedPicker() }.font(PhotoTheme.font(13, .footnote))
                }
                .padding(10).photoCard().padding(.horizontal)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Button { showPhotoGallery = true } label: {
                        Label(startPhotoLabel, systemImage: "photo.on.rectangle")
                    }
                    .disabled(model.isDeleting)
                    Spacer(minLength: 6)
                    if model.startDate != nil {
                        Button("Latest") { model.setStartDate(nil) }
                            .disabled(model.isDeleting)
                    }
                }
                Button("Or start from a date") {
                    selectedStartDate = model.startDate ?? Date()
                    showStartDate = true
                }
                .disabled(model.isDeleting)
                if let startDate = model.startDate {
                    Text("Starting \(startDate.formatted(date: .abbreviated, time: .omitted)) and moving backward")
                        .foregroundStyle(PhotoTheme.ink.opacity(0.75))
                }
                if let notice = model.anchorNotice {
                    Text(notice).foregroundStyle(.orange)
                }
            }
            .font(PhotoTheme.font(14, .body))
            .buttonStyle(.bordered)
            .padding(.horizontal)
            Text("Swipes don't delete. Left = mark for Review • Right = keep. Tap Review to delete marked photos.")
                .font(PhotoTheme.font(15, .body)).foregroundStyle(PhotoTheme.ink).multilineTextAlignment(.center).padding(.horizontal)
            Text("\(model.reviewedCount) of \(model.totalCount) reviewed • \(model.remainingCount) left • \(model.pendingIDs.count) marked")
                .font(PhotoTheme.font(13, .caption)).foregroundStyle(PhotoTheme.ink.opacity(0.8))
                .accessibilityLabel("\(model.reviewedCount) of \(model.totalCount) reviewed, \(model.pendingIDs.count) marked for deletion")

            if let asset = model.currentAsset {
                SwipeCard(asset: asset,
                          onLeft: { model.decide(.pending) },
                          onRight: { model.decide(.keep) })
                    .id(asset.localIdentifier)
                    .padding(.horizontal)
            } else {
                Spacer()
                VStack(spacing: 10) {
                    PixelArt.photos().frame(width: 88, height: 88)
                    Text(model.totalCount == 0
                         ? (model.startDate == nil ? "No photos or videos available. Check your Photos access in Settings."
                            : "No accessible photos on or before this date. Choose a later start date or Latest.")
                         : "All accessible photos reviewed!")
                        .font(PhotoTheme.font(18, .headline)).foregroundStyle(PhotoTheme.ink).multilineTextAlignment(.center)
                    if !model.pendingIDs.isEmpty {
                        Button("Review \(model.pendingIDs.count) marked") { showReview = true }
                            .buttonStyle(.borderedProminent)
                    }
                    if case .deleted(let n) = model.outcome { Text("Deleted \(n) item(s).").foregroundStyle(Color(red: 0.10, green: 0.45, blue: 0.20)) }
                }
                .padding(24).photoCard().padding(.horizontal, 24)
                Spacer()
            }

            HStack(spacing: 24) {
                Button { model.decide(.pending) } label: { Label("Mark for Review", systemImage: "trash") }
                    .tint(.red).accessibilityLabel("Mark for deletion review").disabled(model.currentAsset == nil)
                Button { model.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                    .accessibilityLabel("Undo last swipe").disabled(!model.canUndo)
                Button { model.decide(.keep) } label: { Label("Keep", systemImage: "heart") }
                    .tint(.green).accessibilityLabel("Keep").disabled(model.currentAsset == nil)
            }
            .font(PhotoTheme.font(15, .body))
            .buttonStyle(.bordered).padding(.bottom)
        }
    }
}

private struct SwipeCard: View {
    let asset: PHAsset
    let onLeft: () -> Void
    let onRight: () -> Void
    @State private var offset: CGSize = .zero
    private let threshold: CGFloat = 65

    var body: some View {
        ZStack {
            AssetPreview(asset: asset, playVideo: true)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.95), lineWidth: 4))
                .shadow(color: PhotoTheme.ink.opacity(0.15), radius: 8, y: 4)
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(offset.width < 0 ? Color.red : Color.green, lineWidth: 6)
                .opacity(min(abs(offset.width) / threshold, 1))
            VStack {
                HStack {
                    if offset.width > 20 { badge("KEEP", .green) }
                    Spacer()
                    if offset.width < -20 { badge("REVIEW", .red) }
                }
                Spacer()
            }.padding()
        }
        .offset(x: offset.width, y: offset.height * 0.2)
        .rotationEffect(.degrees(Double(offset.width / 20)))
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 15)
                .onChanged { value in
                    if abs(value.translation.width) > abs(value.translation.height) {
                        offset = value.translation
                    }
                }
                .onEnded { value in
                    let horizontal = value.translation.width
                    let flick = value.predictedEndTranslation.width
                    guard abs(horizontal) > abs(value.translation.height) else {
                        withAnimation { offset = .zero }
                        return
                    }
                    if horizontal < -threshold || (horizontal < -25 && flick < -threshold) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onLeft()
                    } else if horizontal > threshold || (horizontal > 25 && flick > threshold) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onRight()
                    } else {
                        withAnimation { offset = .zero }
                    }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Mark for deletion", onLeft)
        .accessibilityAction(named: "Keep", onRight)
    }

    private func badge(_ text: String, _ color: Color) -> some View {
        Text(text).font(PhotoTheme.font(22, .title2)).foregroundColor(color)
            .padding(8).background(.thinMaterial).cornerRadius(8)
    }
}

/// Loads a thumbnail (images) or a playable item (videos) via PhotoKit. No network access.
struct AssetPreview: View {
    let asset: PHAsset
    var playVideo = false
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.08)
            if let player = player {
                VideoPlayer(player: player)
            } else if let image = image {
                Image(uiImage: image).resizable().scaledToFit()
            } else if failed {
                VStack { Image(systemName: "icloud.slash"); Text("Preview unavailable").font(.caption) }
            } else {
                ProgressView()
            }
            if asset.mediaType == .video && player == nil {
                Image(systemName: "play.circle.fill").font(.largeTitle).foregroundStyle(.white)
            }
        }
        .accessibilityLabel(asset.mediaType == .video ? "Video" : "Photo")
        .onAppear(perform: load)
        .onDisappear { player?.pause(); player = nil }
    }

    private func load() {
        let opts = PHImageRequestOptions()
        opts.deliveryMode = .opportunistic
        opts.isNetworkAccessAllowed = false
        let scale = UIScreen.main.scale
        PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 600 * scale, height: 600 * scale),
                                              contentMode: .aspectFit, options: opts) { img, _ in
            DispatchQueue.main.async {
                if let img = img { self.image = img } else if self.image == nil { self.failed = true }
            }
        }
        if playVideo && asset.mediaType == .video {
            let vo = PHVideoRequestOptions()
            vo.isNetworkAccessAllowed = false
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: vo) { item, _ in
                DispatchQueue.main.async {
                    if let item = item { self.player = AVPlayer(playerItem: item) }
                }
            }
        }
    }
}

struct PhotoReviewView: View {
    @ObservedObject var model: PhotoCleanupModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    @State private var assets: [PHAsset] = []

    var body: some View {
        VStack {
            if assets.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    PixelArt.photos().frame(width: 72, height: 72)
                    Text("No items marked.").font(PhotoTheme.font(16, .body)).foregroundStyle(PhotoTheme.ink)
                }
                .padding(20).photoCard()
                Spacer()
            } else {
                List {
                    ForEach(assets, id: \.localIdentifier) { a in
                        HStack {
                            AssetPreview(asset: a).frame(width: 64, height: 64).clipped().cornerRadius(10)
                            VStack(alignment: .leading) {
                                Text(a.mediaType == .video ? "Video" : "Photo").font(PhotoTheme.font(16, .body)).foregroundStyle(PhotoTheme.ink)
                                if let d = a.creationDate { Text(d.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(PhotoTheme.ink.opacity(0.75)) }
                            }
                            Spacer()
                            Button("Unmark") { model.unmark(a.localIdentifier); refresh() }
                                .buttonStyle(.bordered)
                        }
                        .padding(10).photoCard()
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            outcomeText
            Text("Deleted items move to Recently Deleted in Photos and stay recoverable for about 30 days (unless you empty it). iOS will ask you to confirm.")
                .font(PhotoTheme.font(12, .caption)).foregroundStyle(PhotoTheme.ink.opacity(0.8)).padding(.horizontal)
            Button(role: .destructive) { confirm = true } label: {
                Text("Delete \(assets.count) item(s)…").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(.red).padding()
            .disabled(assets.isEmpty || model.isDeleting)
        }
        .background { PixelWallpaper().ignoresSafeArea() }
        .tint(Color(red: 0.22, green: 0.50, blue: 0.64))
        .navigationTitle("Review")
        .toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("Done") { dismiss() } } }
        .confirmationDialog("Delete \(assets.count) item(s)?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { model.commitDeletion() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This asks Photos to delete the items. They'll go to Recently Deleted.") }
        .onAppear { model.clearOutcome(); refresh() }
        .onChange(of: model.outcome) { _, _ in refresh() }
    }

    @ViewBuilder private var outcomeText: some View {
        switch model.outcome {
        case .deleted(let n): Text("Deleted \(n) item(s).").foregroundStyle(Color(red: 0.10, green: 0.45, blue: 0.20))
        case .cancelled: Text("Deletion cancelled. Nothing was deleted.").foregroundStyle(Color(red: 0.65, green: 0.35, blue: 0.0))
        case .failed(let m): Text("Deletion failed: \(m). Nothing was deleted.").foregroundStyle(Color(red: 0.70, green: 0.10, blue: 0.20))
        case .none: if model.isDeleting { ProgressView() }
        }
    }

    private func refresh() { assets = model.pendingAssets() }
}

private enum PhotoTheme {
    static let ink = Color(red: 0.14, green: 0.27, blue: 0.38)
    static let fill = Color(red: 0.90, green: 0.96, blue: 1.0)
    static func font(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("PixelifySans-Regular", size: size, relativeTo: style)
    }
}

private extension View {
    func photoCard() -> some View {
        self.background(PhotoTheme.fill.opacity(0.88), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 2.5))
            .shadow(color: PhotoTheme.ink.opacity(0.10), radius: 6, y: 3)
    }
}
