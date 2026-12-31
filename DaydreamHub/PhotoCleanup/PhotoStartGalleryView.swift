import SwiftUI
import Photos

/// Browses only PHAssets available to Daydream. Unlike PhotosPickerItem, each
/// thumbnail has a stable localIdentifier that can anchor the sorting timeline.
struct PhotoStartGalleryView: View {
    let onChoose: (PHAsset) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var assets: PHFetchResult<PHAsset>?
    @State private var visibleCount = 120
    @State private var newestFirst = true
    @State private var showMonth = false
    @State private var month = Date()
    @State private var browsingBefore: Date?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 3)

    var body: some View {
        VStack(spacing: 12) {
            Text("Tap the photo or video where you want to begin. Daydream will sort from there toward older items.")
                .font(.footnote).multilineTextAlignment(.center).padding(.horizontal)
            HStack(spacing: 4) {
                sortButton("Newest first", newestFirst: true)
                sortButton("Oldest first", newestFirst: false)
            }
            .padding(4)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal)
            HStack {
                Button("Jump near a month") { showMonth = true }
                Spacer()
                if browsingBefore != nil {
                    Button("All photos") { browsingBefore = nil; reload() }
                }
            }
            .padding(.horizontal)
            if let assets {
                if assets.count == 0 {
                    ContentUnavailableView("No accessible photos here", systemImage: "photo.on.rectangle",
                                           description: Text("Choose a later month or check your Photos access in Settings."))
                } else {
                    let visibleAssets = (0..<min(visibleCount, assets.count)).map { assets.object(at: $0) }
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 5) {
                            ForEach(visibleAssets, id: \.localIdentifier) { asset in
                                Button {
                                    onChoose(asset)
                                    dismiss()
                                } label: {
                                    PhotoGalleryThumbnail(asset: asset)
                                        .frame(height: 112)
                                        .frame(maxWidth: .infinity)
                                        .clipped()
                                        .overlay(alignment: .bottomLeading) {
                                            Text(asset.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? "No date")
                                                .font(.system(size: 9, weight: .semibold))
                                                .lineLimit(1)
                                                .padding(3)
                                                .foregroundStyle(.white)
                                                .background(.black.opacity(0.7))
                                        }
                                }
                                .buttonStyle(.plain)
                                .disabled(asset.creationDate == nil)
                                .accessibilityLabel("Start at \(asset.mediaType == .video ? "video" : "photo") from \(asset.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? "unknown date")")
                            }
                        }
                        .id(newestFirst)
                        .padding(.horizontal, 5)
                        if visibleCount < assets.count {
                            Button(newestFirst ? "Show older photos" : "Show newer photos") {
                                visibleCount = min(assets.count, visibleCount + 120)
                            }
                                .buttonStyle(.bordered).padding(.bottom, 20)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ProgressView("Loading photos…").padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, 12)
        .navigationTitle("Choose starting photo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        .sheet(isPresented: $showMonth) {
            NavigationStack {
                Form {
                    DatePicker("Month to browse", selection: $month, in: ...Date(), displayedComponents: .date)
                    Text("This skips newer months, then shows real photo thumbnails to choose from. It does not delete anything.")
                        .font(.footnote)
                }
                .navigationTitle("Jump near a month")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Cancel") { showMonth = false } }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Show photos") {
                            browsingBefore = PhotoTimelineFilter.endExclusiveOfMonth(for: month)
                            reload()
                            showMonth = false
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
        .onAppear { if assets == nil { reload() } }
    }

    private func sortButton(_ title: String, newestFirst selectedOrder: Bool) -> some View {
        Button {
            guard newestFirst != selectedOrder else { return }
            newestFirst = selectedOrder
            browsingBefore = nil
            reload()
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(newestFirst == selectedOrder ? Color.white : Color.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background {
                    if newestFirst == selectedOrder {
                        RoundedRectangle(cornerRadius: 8).fill(Color.accentColor)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(newestFirst == selectedOrder ? .isSelected : [])
    }

    private func reload() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: !newestFirst)]
        let media = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        if let browsingBefore {
            options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                media, NSPredicate(format: "creationDate < %@", browsingBefore as NSDate)
            ])
        } else { options.predicate = media }
        assets = PHAsset.fetchAssets(with: options)
        visibleCount = 120
    }
}

private struct PhotoGalleryThumbnail: View {
    let asset: PHAsset
    @State private var image: UIImage?
    @State private var requestID = PHInvalidImageRequestID
    @State private var requestGeneration = 0

    var body: some View {
        ZStack {
            Color.gray.opacity(0.2)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { ProgressView() }
            if asset.mediaType == .video {
                Image(systemName: "play.circle.fill").foregroundStyle(.white).shadow(radius: 2)
            }
        }
        .onAppear(perform: load)
        .onDisappear {
            requestGeneration += 1
            if requestID != PHInvalidImageRequestID { PHImageManager.default().cancelImageRequest(requestID) }
            requestID = PHInvalidImageRequestID
            image = nil
        }
    }

    private func load() {
        requestGeneration += 1
        let generation = requestGeneration
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = false
        requestID = PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 320, height: 320),
                                                          contentMode: .aspectFill, options: options) { result, _ in
            DispatchQueue.main.async {
                if generation == requestGeneration, let result { image = result }
            }
        }
    }
}
