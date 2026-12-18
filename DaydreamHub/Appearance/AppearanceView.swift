import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

struct AppearanceView: View {
    @State private var importing = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var exportURL: URL?
    @State private var message: String?

    var body: some View {
        ZStack {
            PixelWallpaper().ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    PixelCard(title: "Icon artwork", fill: Color(red: 0.84, green: 0.97, blue: 0.90)) {
                        if let image {
                            Image(uiImage: image).resizable().scaledToFit().frame(height: 180)
                                .frame(maxWidth: .infinity)
                                .clipShape(Rectangle())
                                .overlay(Rectangle().stroke(PixelStyle.ink, lineWidth: 3))
                        }
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            PixelButtonLabel(text: "Choose from Photos", systemImage: "photo.on.rectangle")
                        }
                        Button { importing = true } label: {
                            PixelButtonLabel(text: "Choose from Files", systemImage: "folder")
                        }
                        if let exportURL {
                            ShareLink(item: exportURL) {
                                PixelButtonLabel(text: "Share icon image", systemImage: "square.and.arrow.up")
                            }
                        }
                    }
                    PixelCard(title: "Home Screen launcher", fill: Color(red: 0.91, green: 0.86, blue: 1)) {
                        Text("1. Export your image above.\n2. In Apple's Shortcuts app, create a shortcut with the Open App action and choose the app.\n3. Tap Share → Add to Home Screen. Choose your exported image as its icon.")
                            .pixelBody()
                        Text("This makes a shortcut to an app. It cannot replace the app's actual icon or its notification badge.")
                            .pixelBody(size: 12).opacity(0.75)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("Appearance")
        .tint(Color(red: 0.24, green: 0.54, blue: 0.46))
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { throw ImportError.unavailable }
                    try prepareImage(data)
                } catch { message = error.localizedDescription }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.png, .jpeg]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                try prepareImage(Data(contentsOf: url))
            } catch { message = error.localizedDescription }
        }
        .alert("Could not import image", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    private func prepareImage(_ data: Data) throws {
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 2048
              ] as CFDictionary) else { throw ImportError.unavailable }
        let source = UIImage(cgImage: thumbnail)
        let canvas = CGSize(width: 1024, height: 1024)
        let renderer = UIGraphicsImageRenderer(size: canvas, format: {
            let format = UIGraphicsImageRendererFormat()
            format.opaque = true
            return format
        }())
        let output = renderer.image { context in
            UIColor.white.setFill()
            context.cgContext.fill(CGRect(origin: .zero, size: canvas))
            let scale = max(canvas.width / source.size.width, canvas.height / source.size.height)
            let size = CGSize(width: source.size.width * scale, height: source.size.height * scale)
            source.draw(in: CGRect(x: (canvas.width - size.width) / 2,
                                   y: (canvas.height - size.height) / 2,
                                   width: size.width, height: size.height))
        }
        guard let png = output.pngData() else { throw ImportError.unavailable }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("daydream-icon-\(UUID().uuidString).png")
        try png.write(to: destination, options: .atomic)
        image = output
        exportURL = destination
    }

    private enum ImportError: LocalizedError {
        case unavailable
        var errorDescription: String? { "Choose an image that iOS can open." }
    }
}


// MARK: - Keyboard customization

private enum KeyboardStore {
    static let suiteName = DaydreamAppGroup.identifier
    static let defaults = UserDefaults(suiteName: suiteName) ?? .standard
    private static let keys = ["keyboardTheme", "keyboardBackgroundHex", "keyboardKeyHex", "keyboardInkHex",
                               "keyboardBackdrop", "keyboardFont", "keyboardKeySize",
                               "keyboardCustomFontFile", "keyboardCustomFontName"]

    // The simulator can replace an App Group container during test reinstalls.
    // Keep a second on-device copy in the app container, then restore on next launch.
    static func backUp() {
        for key in keys {
            guard let value = defaults.object(forKey: key) else { continue }
            UserDefaults.standard.set(value, forKey: "savedKeyboard.\(key)")
        }
    }

    static func restoreIfNeeded() {
        guard UserDefaults(suiteName: suiteName) != nil,
              defaults.object(forKey: "keyboardTheme") == nil else { return }
        for key in keys {
            if let value = UserDefaults.standard.object(forKey: "savedKeyboard.\(key)") {
                defaults.set(value, forKey: key)
            }
        }
    }
}

enum KeyboardPhotoStore {
    static let fileName = "keyboard-background.jpg"
    static let maxSize = CGSize(width: 1200, height: 800)

    enum StoreError: LocalizedError {
        case unreadable, encodeFailed, noLocalStorage
        var errorDescription: String? {
            switch self {
            case .unreadable: return "Choose a photo or image file that iOS can open."
            case .encodeFailed: return "Couldn't prepare that image. Try a different one."
            case .noLocalStorage: return "Couldn't access this app's local photo storage. Try again later."
            }
        }
    }

    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: KeyboardStore.suiteName)?
            .appendingPathComponent(fileName)
    }

    private static var localBackupURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return base.appendingPathComponent(fileName)
    }

    static func load() -> UIImage? { load(sharedURL: url, backupURL: localBackupURL) }

    static func load(sharedURL: URL?, backupURL: URL?) -> UIImage? {
        if let backup = backupURL, let data = try? Data(contentsOf: backup),
           let image = UIImage(data: data) {
            if let sharedURL { try? data.write(to: sharedURL, options: .atomic) }
            return image
        }
        guard let sharedURL, let data = try? Data(contentsOf: sharedURL),
              let image = UIImage(data: data) else { return nil }
        if let backup = backupURL {
            try? FileManager.default.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: backup, options: .atomic)
        }
        return image
    }

    /// Resizes to fit within 1200x800 (never upscales) and writes JPEG atomically. Local only.
    static func save(_ data: Data) throws -> UIImage {
        guard let backup = localBackupURL else { throw StoreError.noLocalStorage }
        return try save(data, backup: backup, sharedURL: url)
    }

    static func save(_ data: Data, backup: URL, sharedURL: URL?) throws -> UIImage {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 2400
              ] as CFDictionary) else { throw StoreError.unreadable }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let k = min(1, maxSize.width / w, maxSize.height / h)
        let size = CGSize(width: max(1, (w * k).rounded()), height: max(1, (h * k).rounded()))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1; fmt.opaque = true
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = out.jpegData(compressionQuality: 0.75) else { throw StoreError.encodeFailed }
        try FileManager.default.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
        try jpeg.write(to: backup, options: .atomic)
        if let sharedURL { try? jpeg.write(to: sharedURL, options: .atomic) }
        return out
    }

    static func remove() {
        if let url { try? FileManager.default.removeItem(at: url) }
        if let backup = localBackupURL { try? FileManager.default.removeItem(at: backup) }
    }
}

private struct KeyboardPreset: Identifiable {
    let id: String, name: String, background: String, key: String, ink: String
    static let all = [
        KeyboardPreset(id: "strawberry", name: "Strawberry", background: "FFE0EB", key: "FFFFFF", ink: "7A3350"),
        KeyboardPreset(id: "lavender", name: "Lavender", background: "E8DBFF", key: "FFFFFF", ink: "4E3A7A"),
        KeyboardPreset(id: "mint", name: "Mint", background: "D6F7E6", key: "FFFFFF", ink: "245C4A"),
        KeyboardPreset(id: "night", name: "Night", background: "2A2540", key: "443D66", ink: "F3EEFF")
    ]
}

private extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&v)
        self.init(.sRGB, red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255, opacity: 1)
    }
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ x: CGFloat) -> Int { max(0, min(255, Int((x * 255).rounded()))) }
        return String(format: "%02X%02X%02X", c(r), c(g), c(b))
    }
}

struct KeyboardGuideView: View {
    @AppStorage("keyboardTheme", store: KeyboardStore.defaults) private var theme = "strawberry"
    @AppStorage("keyboardBackgroundHex", store: KeyboardStore.defaults) private var backgroundHex = "FFE0EB"
    @AppStorage("keyboardKeyHex", store: KeyboardStore.defaults) private var keyHex = "FFFFFF"
    @AppStorage("keyboardInkHex", store: KeyboardStore.defaults) private var inkHex = "7A3350"
    @AppStorage("keyboardBackdrop", store: KeyboardStore.defaults) private var backdrop = "solid"
    @AppStorage("keyboardFont", store: KeyboardStore.defaults) private var fontName = "rounded"
    @AppStorage("keyboardKeySize", store: KeyboardStore.defaults) private var keySize = 1.0
    @State private var exampleText = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var photoFiles = false
    @State private var photo: UIImage?
    @State private var photoError: String?
    @State private var photoNotice: String?
    @State private var showingFullPreview = false
    @AppStorage("keyboardCustomFontName", store: KeyboardStore.defaults) private var customFontName = ""
    @State private var fontFiles = false
    @State private var fontError: String?
    @State private var fontNotice: String?
    @State private var customFontReady: String?

    private func refreshCustomFont() {
        do {
            customFontReady = try KeyboardFontStore.recover()
            if fontName == "custom" && customFontReady == nil {
                fontError = "Custom font is selected but no font is saved. Using Round until you choose one."
            }
        } catch {
            customFontReady = nil
            fontError = error.localizedDescription
        }
    }

    private func importFont(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let name = try KeyboardFontStore.importFont(from: url)
            customFontReady = name
            fontName = "custom"
            fontError = nil
            fontNotice = "Font \(name) saved to the shared App Group. The keyboard uses it once Allow Full Access is on and you switch away from the keyboard and back."
            KeyboardStore.backUp()
        } catch {
            fontNotice = nil
            fontError = error.localizedDescription
        }
    }

    private func resetFont() {
        KeyboardFontStore.reset()
        customFontReady = nil
        fontName = fontName == "custom" ? "rounded" : fontName
        fontError = nil
        fontNotice = "Custom font removed. Keyboard font set back to Round."
        KeyboardStore.backUp()
    }

    private func savePhoto(_ data: Data) async {
        do {
            let img = try await Task.detached(priority: .userInitiated) { try KeyboardPhotoStore.save(data) }.value
            photo = img; backdrop = "photo"; photoError = nil
            photoNotice = "Photo saved for preview. The live keyboard also needs a shared App Group and Allow Full Access; switch to another keyboard and back to reload it."
        } catch {
            photoNotice = nil
            photoError = error.localizedDescription
        }
    }

    private func removePhoto() {
        KeyboardPhotoStore.remove()
        photo = nil; photoError = nil
        photoNotice = "Photo removed. Backdrop set back to Solid."
        backdrop = "solid"
    }

    private func fontOption(id: String, label: String) -> some View {
        Button { fontName = id } label: {
            Text(label)
                .font(KeyboardFontStore.swiftUIFont(id, size: 16, customName: customFontReady))
                .foregroundStyle(PixelStyle.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity).padding(8)
                .background(fontName == id ? Color(red: 1, green: 0.98, blue: 0.91) : .white)
                .overlay(Rectangle().stroke(PixelStyle.ink, lineWidth: fontName == id ? 4 : 2))
        }.buttonStyle(.plain)
    }

    private func colorBinding(_ hex: Binding<String>) -> Binding<Color> {
        Binding(get: { Color(hex: hex.wrappedValue) }, set: { hex.wrappedValue = $0.hexString; theme = "custom" })
    }

    var body: some View {
        ZStack {
            PixelWallpaper().ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    PixelCard(title: "Your keyboard look", fill: Color(red: 1, green: 0.98, blue: 0.91)) {
                        KeyboardStyleSample(background: Color(hex: backgroundHex), key: Color(hex: keyHex),
                                            ink: Color(hex: inkHex), backdrop: backdrop, font: fontName, customFont: customFontReady,
                                            photo: backdrop == "photo" ? photo : nil)
                        Button { showingFullPreview = true } label: {
                            PixelButtonLabel(text: "View full-size keyboard", systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                        Text("Style preview only. To apply it, allow Full Access and switch away from Daydream Keyboard and back.")
                            .pixelBody(size: 12).opacity(0.8)
                        if backdrop == "photo" && photo == nil {
                            Text("Photo unavailable. Choose an image again below.").pixelBody(size: 12)
                        }
                    }
                    PixelCard(title: "Theme", fill: Color(red: 1, green: 0.88, blue: 0.92)) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                            ForEach(KeyboardPreset.all) { p in
                                Button {
                                    theme = p.id; backgroundHex = p.background; keyHex = p.key; inkHex = p.ink
                                } label: {
                                    HStack(spacing: 6) {
                                        Rectangle().fill(Color(hex: p.background)).frame(width: 16, height: 16)
                                            .overlay(Rectangle().stroke(PixelStyle.ink, lineWidth: 2))
                                        Text(p.name).pixelBody(size: 14)
                                    }
                                    .frame(maxWidth: .infinity).padding(8)
                                    .background(theme == p.id ? Color(hex: p.background) : .white)
                                    .overlay(Rectangle().stroke(PixelStyle.ink, lineWidth: theme == p.id ? 4 : 2))
                                }.buttonStyle(.plain)
                            }
                        }
                        ColorPicker("Background", selection: colorBinding($backgroundHex), supportsOpacity: false).pixelBody()
                        ColorPicker("Keys", selection: colorBinding($keyHex), supportsOpacity: false).pixelBody()
                        ColorPicker("Letters", selection: colorBinding($inkHex), supportsOpacity: false).pixelBody()
                    }
                    PixelCard(title: "Style", fill: Color(red: 0.91, green: 0.86, blue: 1)) {
                        Text("Backdrop").pixelBody(size: 13)
                        Picker("Backdrop", selection: $backdrop) {
                            Text("Solid").tag("solid"); Text("Dots").tag("dots"); Text("Checker").tag("checker")
                        }.pickerStyle(.segmented)
                        if backdrop == "photo" {
                            Text("Photo backdrop is on. Tap Solid, Dots or Checker to switch back, or Remove Photo.")
                                .pixelBody(size: 12).opacity(0.75)
                        }
                        Text("Background photo").pixelBody(size: 13)
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            PixelButtonLabel(text: "Choose from Photos", systemImage: "photo.on.rectangle")
                        }
                        Button { photoFiles = true } label: {
                            PixelButtonLabel(text: "Choose from Files", systemImage: "folder")
                        }
                        if photo != nil || backdrop == "photo" {
                            Button(role: .destructive) { removePhoto() } label: {
                                PixelButtonLabel(text: "Remove Photo", systemImage: "trash")
                            }
                        }
                        if let photoError {
                            Text(photoError).pixelBody(size: 12).foregroundStyle(.red)
                        }
                        if let photoNotice {
                            Text(photoNotice).pixelBody(size: 12).opacity(0.85)
                        }
                        Text("The photo is resized on this device (max 1200×800) and stored locally for preview. When a shared App Group is available it is also copied there for the keyboard. It is never uploaded.")
                            .pixelBody(size: 12).opacity(0.75)
                        Text("Font").pixelBody(size: 13)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                            ForEach(KeyboardFontStore.builtIn, id: \.id) { option in
                                fontOption(id: option.id, label: option.label)
                            }
                            if customFontReady != nil {
                                fontOption(id: "custom", label: customFontReady ?? "Custom")
                            }
                        }
                        Button { fontFiles = true } label: {
                            PixelButtonLabel(text: "Import font (.ttf / .otf)", systemImage: "textformat")
                        }
                        if customFontReady != nil || !customFontName.isEmpty {
                            Button(role: .destructive) { resetFont() } label: {
                                PixelButtonLabel(text: "Reset custom font", systemImage: "arrow.counterclockwise")
                            }
                        }
                        if let fontError {
                            Text(fontError).pixelBody(size: 12).foregroundStyle(.red)
                        }
                        if let fontNotice {
                            Text(fontNotice).pixelBody(size: 12).opacity(0.85)
                        }
                        Text("Fonts must be OTF or TTF, up to 5 MB, chosen by you from Files. The file is copied only into the shared App Group container and a local backup on this device. Nothing is downloaded or uploaded. Only use fonts you have the licence for.")
                            .pixelBody(size: 12).opacity(0.75)
                        HStack {
                            Text("Key size").pixelBody(size: 13)
                            Spacer()
                            Text(String(format: "%.0f%%", keySize * 100)).pixelBody(size: 13)
                        }
                        Slider(value: $keySize, in: 0.9...1.15, step: 0.01)
                    }
                    PixelCard(title: "Turn it on", fill: Color(red: 0.84, green: 0.94, blue: 1)) {
                        Text("1. Open Settings → General → Keyboard → Keyboards → Add New Keyboard, then choose Daydream Keyboard.\n2. Tap Daydream Keyboard in that list and switch on Allow Full Access.\n3. Back here, tap the box below, then press and hold the globe or emoji key and choose Daydream Keyboard.")
                            .pixelBody()
                        Text("Why Full Access? iOS only lets a keyboard read settings shared with its app when Full Access is on. Daydream Keyboard stays offline and does not send what you type anywhere, but Full Access is a broad iOS permission, so turn it on only if you're comfortable with that. Without it the keyboard uses its default look. The keyboard contains no networking code.")
                            .pixelBody(size: 12).opacity(0.8)
                        Text("Tap 😀 on the live keyboard for the offline Unicode emoji picker (3,963 emoji and variants). Hold 🌐 for Apple's own Emoji keyboard, including Genmoji and stickers, or for Chinese, Simplified → Pinyin after adding those keyboards in iOS Settings. Apple's keyboards do not use Daydream's colors or fonts.")
                            .pixelBody(size: 12).opacity(0.8)
                        Text("After changing settings or the photo, switch to another keyboard and back (tap the globe) to reload. Even with Allow Full Access on, a simulator build made with CODE_SIGNING_ALLOWED=NO may not share App Group entitlements, so the keyboard may not see these settings or the photo there. Test on a signed build, ideally on a real device.")
                            .pixelBody(size: 12).opacity(0.8)
                    }
                    PixelCard(title: "Test it", fill: Color(red: 0.84, green: 0.97, blue: 0.90)) {
                        TextField("Tap here to try your keyboard", text: $exampleText)
                            .textInputAutocapitalization(.sentences)
                            .font(.custom("PixelifySans-Regular", size: 16, relativeTo: .body))
                            .padding(10).background(Color.white)
                            .overlay(Rectangle().stroke(PixelStyle.ink, lineWidth: 3))
                        Text("Try these:\n• Type English to see local word suggestions; tap a suggestion or use space for conservative autocorrect.\n• Hold a character key to see its key preview.\n• 😀 opens emoji categories; scroll for variants.\n• Hold 🌐 to switch to Apple's Emoji or Chinese keyboard.")
                            .pixelBody(size: 13)
                        Text("Passwords, some number fields, and apps that disallow third-party keyboards use the system keyboard instead.")
                            .pixelBody(size: 12).opacity(0.75)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("Keyboard")
        .tint(Color(red: 0.48, green: 0.33, blue: 0.65))
        .sheet(isPresented: $showingFullPreview) {
            NavigationStack {
                ZStack {
                    PixelWallpaper().ignoresSafeArea()
                    VStack(spacing: 20) {
                        Spacer()
                        KeyboardPreview(background: Color(hex: backgroundHex), key: Color(hex: keyHex),
                                        ink: Color(hex: inkHex), backdrop: backdrop, font: fontName, customFont: customFontReady,
                                        scale: keySize, photo: backdrop == "photo" ? photo : nil)
                            .padding(.horizontal, 8)
                        Text("Full layout preview · the live keyboard updates when you switch away and back.")
                            .pixelBody(size: 14).multilineTextAlignment(.center).padding(.horizontal, 20)
                        Spacer()
                    }
                }
                .navigationTitle("Keyboard preview")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { showingFullPreview = false } } }
            }
            .presentationDetents([.large])
        }
        .onAppear {
            KeyboardStore.restoreIfNeeded()
            refreshCustomFont()
            photo = KeyboardPhotoStore.load()
        }
        .onChange(of: theme) { _, _ in KeyboardStore.backUp() }
        .onChange(of: backgroundHex) { _, _ in KeyboardStore.backUp() }
        .onChange(of: keyHex) { _, _ in KeyboardStore.backUp() }
        .onChange(of: inkHex) { _, _ in KeyboardStore.backUp() }
        .onChange(of: backdrop) { _, _ in KeyboardStore.backUp() }
        .onChange(of: fontName) { _, _ in KeyboardStore.backUp() }
        .onChange(of: customFontName) { _, _ in KeyboardStore.backUp() }
        .fileImporter(isPresented: $fontFiles, allowedContentTypes: KeyboardFontStore.fontContentTypes) { importFont($0) }
        .onChange(of: keySize) { _, _ in KeyboardStore.backUp() }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                defer { photoItem = nil }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { throw KeyboardPhotoStore.StoreError.unreadable }
                    await savePhoto(data)
                } catch { photoNotice = nil; photoError = error.localizedDescription }
            }
        }
        .fileImporter(isPresented: $photoFiles, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                Task { await savePhoto(data) }
            } catch { photoNotice = nil; photoError = error.localizedDescription }
        }
    }
}

private struct KeyboardStyleSample: View {
    let background: Color, key: Color, ink: Color
    let backdrop: String, font: String, customFont: String?
    let photo: UIImage?

    private func sampleFont(_ size: CGFloat) -> Font {
        KeyboardFontStore.swiftUIFont(font, size: size, customName: customFont)
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(["A", "B", "C", "123", "😀"], id: \.self) { label in
                Text(label)
                    .font(sampleFont(label.count > 1 ? 16 : 23))
                    .foregroundStyle(ink)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(key, in: RoundedRectangle(cornerRadius: 8))
                    .shadow(color: ink.opacity(0.16), radius: 1, y: 2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background {
            if let photo {
                GeometryReader { geometry in
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                        .overlay(background.opacity(0.35))
                }
            } else {
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(background))
                    let step: CGFloat = 14
                    if backdrop == "dots" || backdrop == "checker" {
                        for (row, y) in stride(from: CGFloat(0), to: size.height, by: step).enumerated() {
                            for (col, x) in stride(from: CGFloat(0), to: size.width, by: step).enumerated() {
                                if backdrop == "checker" && (row + col) % 2 != 0 { continue }
                                let edge: CGFloat = backdrop == "dots" ? 3 : step
                                context.fill(Path(CGRect(x: x, y: y, width: edge, height: edge)),
                                             with: .color(ink.opacity(backdrop == "dots" ? 0.15 : 0.07)))
                            }
                        }
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PixelStyle.ink, lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of your keyboard colors, font, and background")
    }
}

private struct WeightedRow: Layout {
    var spacing: CGFloat = 5
    struct Weight: LayoutValueKey { static let defaultValue: CGFloat = 1 }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 300, height: proposal.height ?? 46)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let weights = subviews.map { $0[Weight.self] }
        let total = weights.reduce(0, +)
        let avail = bounds.width - spacing * CGFloat(subviews.count - 1)
        var x = bounds.minX
        for (v, w) in zip(subviews, weights) {
            let width = avail * w / total
            v.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

/// Mirrors the real keyboard's letters page (46pt rows, 8pt row gap, 5pt key gap, 8pt corners),
/// laid out at a 390pt design width and scaled down to fit.
private struct KeyboardPreview: View {
    let background: Color, key: Color, ink: Color
    let backdrop: String, font: String, customFont: String?, scale: Double
    let photo: UIImage?

    private let designWidth: CGFloat = 390

    private func f(_ size: CGFloat) -> Font {
        KeyboardFontStore.swiftUIFont(font, size: size, customName: customFont)
    }

    /// Same as keyboard: special keys = key blended 14% toward ink.
    private var special: Color {
        var kr: CGFloat = 0, kg: CGFloat = 0, kb: CGFloat = 0, ka: CGFloat = 0
        var ir: CGFloat = 0, ig: CGFloat = 0, ib: CGFloat = 0, ia: CGFloat = 0
        UIColor(key).getRed(&kr, green: &kg, blue: &kb, alpha: &ka)
        UIColor(ink).getRed(&ir, green: &ig, blue: &ib, alpha: &ia)
        return Color(red: kr + (ir - kr) * 0.14, green: kg + (ig - kg) * 0.14, blue: kb + (ib - kb) * 0.14)
    }

    private var rowHeight: CGFloat { 46 * scale }
    private var designHeight: CGFloat { 4 * rowHeight + 3 * 8 + 14 }

    private func keyCap(_ t: String, _ w: CGFloat = 1, special isSpecial: Bool = false) -> some View {
        Text(t).font(f(t.count > 1 ? 15 : 22)).foregroundStyle(ink)
            .minimumScaleFactor(0.6).lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isSpecial ? special : key))
            .shadow(color: ink.opacity(0.18), radius: 0.5, x: 0, y: 1)
            .layoutValue(key: WeightedRow.Weight.self, value: w)
    }

    private func row<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        WeightedRow { c() }.frame(height: rowHeight)
    }

    private var keys: some View {
        VStack(spacing: 8) {
            row { ForEach(Array("QWERTYUIOP"), id: \.self) { keyCap(String($0).lowercased()) } }
            row {
                Color.clear.layoutValue(key: WeightedRow.Weight.self, value: 0.5)
                ForEach(Array("ASDFGHJKL"), id: \.self) { keyCap(String($0).lowercased()) }
                Color.clear.layoutValue(key: WeightedRow.Weight.self, value: 0.5)
            }
            row {
                keyCap("⇧", 1.4, special: true)
                ForEach(Array("ZXCVBNM"), id: \.self) { keyCap(String($0).lowercased()) }
                keyCap("⌫", 1.4, special: true)
            }
            row {
                keyCap("123", 1.3, special: true)
                keyCap("😀", 1, special: true)
                keyCap("🌐", 1, special: true)
                keyCap("space", 4)
                keyCap(".", 1)
                keyCap("return", 1.7, special: true)
            }
        }
        .padding(.horizontal, 3).padding(.vertical, 7)
        .frame(width: designWidth, height: designHeight)
    }

    private var backdropView: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(background))
            let step: CGFloat = 12
            switch backdrop {
            case "dots":
                for x in stride(from: CGFloat(6), to: size.width, by: step) {
                    for y in stride(from: CGFloat(6), to: size.height, by: step) {
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3)), with: .color(ink.opacity(0.18)))
                    }
                }
            case "checker":
                for (xi, x) in stride(from: CGFloat(0), to: size.width, by: step).enumerated() {
                    for (yi, y) in stride(from: CGFloat(0), to: size.height, by: step).enumerated() where (xi + yi) % 2 == 0 {
                        ctx.fill(Path(CGRect(x: x, y: y, width: step, height: step)), with: .color(ink.opacity(0.08)))
                    }
                }
            default: break
            }
        }
        .frame(width: designWidth, height: designHeight)
    }

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / designWidth
            ZStack {
                if let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: designWidth, height: designHeight).clipped()
                } else {
                    backdropView
                }
                keys
            }
            .frame(width: designWidth, height: designHeight)
            .clipped()
            .scaleEffect(k, anchor: .topLeading)
            .frame(width: geo.size.width, height: designHeight * k, alignment: .topLeading)
        }
        .aspectRatio(designWidth / designHeight, contentMode: .fit)
        .overlay(Rectangle().stroke(PixelStyle.ink, lineWidth: 3))
    }
}

// MARK: - Pixel styling helpers

private enum PixelStyle {
    static let ink = Color(red: 0.25, green: 0.18, blue: 0.35)
}

private extension View {
    func pixelBody(size: CGFloat = 15) -> some View {
        self.font(.custom("PixelifySans-Regular", size: size, relativeTo: .body))
            .foregroundStyle(PixelStyle.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PixelCard<Content: View>: View {
    let title: String, fill: Color
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.custom("PixelifySans-Regular", size: 20, relativeTo: .headline))
                .foregroundStyle(PixelStyle.ink)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill)
        .overlay(Rectangle().stroke(PixelStyle.ink, lineWidth: 3))
        .background(Rectangle().fill(PixelStyle.ink).offset(x: 4, y: 4))
    }
}

private struct PixelButtonLabel: View {
    let text: String, systemImage: String
    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.custom("PixelifySans-Regular", size: 16, relativeTo: .body))
            .foregroundStyle(PixelStyle.ink)
            .frame(maxWidth: .infinity).padding(10)
            .background(Color.white)
            .overlay(Rectangle().stroke(PixelStyle.ink, lineWidth: 3))
    }
}
