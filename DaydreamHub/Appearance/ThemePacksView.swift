import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

private let themeInk = Color(red: 0.28, green: 0.20, blue: 0.38)

private extension View {
    func themeFont(_ size: CGFloat, _ style: Font.TextStyle = .body) -> some View {
        font(.custom("PixelifySans-Regular", size: size, relativeTo: style))
    }

    func themePanel(_ fill: Color = .white.opacity(0.88)) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white, lineWidth: 3))
    }
}

private extension Color {
    var themeHexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ x: CGFloat) -> Int { max(0, min(255, Int((x * 255).rounded()))) }
        return String(format: "%02X%02X%02X", c(r), c(g), c(b))
    }
}

// MARK: - Preview

/// Mini mock-up of a Quick Launcher widget plus a keyboard strip in the pack's style.
struct ThemePackPreview: View {
    let pack: ThemePack
    var photo: UIImage? = nil

    private var bg: Color { Color(themeHex: pack.widgetBackground) }
    private var tile: Color { Color(themeHex: pack.widgetTile) }
    private var ink: Color { Color(themeHex: pack.widgetInk) }
    private var border: Color { Color(themeHex: pack.widgetBorder) }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                artPanel.frame(maxWidth: .infinity)
                miniTile(PixelArt.gift(), "Birthdays")
                miniTile(PixelArt.music(), "Music")
            }
            .padding(9)
            .frame(height: 128)
            .background {
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(bg))
                    ThemeMotifPainter.paint(pack.widgetMotif, in: context, size: size, accent: border)
                    if [.stars, .confetti, .checker].contains(pack.widgetMotif) {
                        for y in stride(from: CGFloat(6), to: size.height, by: 17) {
                            for x in stride(from: CGFloat(6), to: size.width, by: 17) {
                                context.fill(Path(CGRect(x: x, y: y, width: 3, height: 3)), with: .color(border.opacity(0.22)))
                            }
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            keyboardStrip
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of \(pack.name) on a widget and keyboard")
    }

    @ViewBuilder private var artPanel: some View {
        ZStack {
            LinearGradient(colors: [tile.opacity(0.75), bg.opacity(0.4)], startPoint: .top, endPoint: .bottom)
            if pack.illustration == .photo {
                Color.clear.overlay { ThemeIllustrationView(pack: pack, photo: photo) }.clipped()
            } else if pack.illustration != .none {
                ThemeIllustrationView(pack: pack).padding(5)
            } else {
                PixelArt.star(border).frame(width: 26, height: 26)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(border.opacity(0.85), lineWidth: 1.6))
    }

    private func miniTile(_ art: PixelSprite, _ title: String) -> some View {
        VStack(spacing: 4) {
            art.frame(width: 34, height: 34)
            Text(title).font(.custom("PixelifySans-Regular", size: 11)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [tile, bg.opacity(0.66)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(border.opacity(0.82), lineWidth: 1.6))
    }

    private var keyboardStrip: some View {
        let kbBackground = Color(themeHex: pack.keyboardBackground)
        let kbKey = Color(themeHex: pack.keyboardKey)
        let kbInk = Color(themeHex: pack.keyboardInk)
        return HStack(spacing: 5) {
            ForEach(["q", "w", "e", "r", "t", "y", "space"], id: \.self) { label in
                Text(label)
                    .font(KeyboardFontStore.swiftUIFont(pack.keyboardFont, size: label.count > 1 ? 12 : 17, customName: nil))
                    .foregroundStyle(kbInk)
                    .frame(maxWidth: label.count > 1 ? 80 : .infinity).frame(height: 30)
                    .background(kbKey, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(7)
        .background {
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(kbBackground))
                context.withCGContext { cg in
                    KeyboardMotif.draw(pack.keyboardBackdrop, in: cg, bounds: CGRect(origin: .zero, size: size), accent: UIColor(kbInk))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Gallery

struct ThemePacksView: View {
    @StateObject private var manager = ThemePackManager.shared
    @State private var editing: ThemePack?
    @State private var isNew = false
    @State private var confirmDelete: ThemePack?
    @State private var notice: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        PixelArt.star().frame(width: 24, height: 24)
                        Text("Theme packs").themeFont(28, .title)
                    }
                    Text("One tap restyles your widgets and Daydream Keyboard together. Make your own with your colors, a motif and an illustration or photo.")
                        .themeFont(15)
                    if let notice { Text(notice).themeFont(13).foregroundStyle(Color(red: 0.18, green: 0.45, blue: 0.36)) }
                    if let error = manager.lastError { Text(error).themeFont(13).foregroundStyle(.red) }
                }
                .themePanel()

                Button {
                    var start = ThemePack.flowery
                    start.id = ThemePackManager.newID(); start.name = "My Theme"; start.tagline = ""; start.builtIn = false
                    isNew = true; editing = start
                } label: {
                    Label("Create a theme pack", systemImage: "plus.circle.fill")
                        .themeFont(17).frame(maxWidth: .infinity).padding(12)
                        .background(Color(red: 1, green: 0.95, blue: 0.80), in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(themeInk.opacity(0.5), lineWidth: 2))
                }
                .buttonStyle(.plain)

                ForEach(manager.all) { pack in card(pack) }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Use it on your Home Screen").themeFont(19, .headline)
                    Text("Long-press a Daydream Quick Launcher widget → Edit Widget → Theme → Applied Theme Pack. New widgets use it automatically. Keep Background Pattern on Match Theme to get the pack's motif, and Show Illustration on for the artwork. The Music widget follows the applied pack by itself.")
                        .themeFont(14)
                    Text("Keyboard: the pack sets colors, backdrop and font. Allow Full Access for Daydream Keyboard, then switch to another keyboard and back to reload it.")
                        .themeFont(13).opacity(0.85)
                    Text("The Dan Heng pack is an unofficial fan color theme; Honkai: Star Rail and its characters belong to HoYoverse. Tap Add your picture to use an image you have of him. Pixel style turns it into pixel art on this iPhone.")
                        .themeFont(12).opacity(0.75)
                }
                .themePanel(Color(red: 0.86, green: 0.96, blue: 0.91))
            }
            .foregroundStyle(themeInk)
            .padding(18)
        }
        .background { PixelWallpaper().ignoresSafeArea() }
        .navigationTitle("Theme Packs")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { manager.reload() }
        .sheet(item: $editing) { pack in
            NavigationStack {
                ThemePackEditor(pack: pack, isNew: isNew) { saved, applied in
                    editing = nil
                    notice = applied ? "Applied \(saved.name)." : "Saved \(saved.name)."
                }
            }
        }
        .confirmationDialog("Delete this theme pack?", isPresented: Binding(get: { confirmDelete != nil },
                                                                            set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible, presenting: confirmDelete) { pack in
            Button("Delete \(pack.name)", role: .destructive) { manager.delete(pack); notice = "Deleted \(pack.name)." }
        } message: { _ in Text("Widgets using it fall back to their default look. This can't be undone.") }
    }

    private func card(_ pack: ThemePack) -> some View {
        let active = manager.activeID == pack.id
        return VStack(alignment: .leading, spacing: 10) {
            ThemePackPreview(pack: pack)
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.name).themeFont(19, .headline)
                    if !pack.tagline.isEmpty { Text(pack.tagline).themeFont(13).opacity(0.8) }
                }
                Spacer()
                if active { Label("Applied", systemImage: "checkmark.seal.fill").themeFont(13) }
            }
            HStack(spacing: 8) {
                Button {
                    manager.apply(pack); notice = "Applied \(pack.name) to widgets and keyboard."
                } label: { pill(active ? "Re-apply" : "Apply", "paintbrush.fill", prominent: true) }
                Button {
                    if pack.builtIn {
                        var copy = pack
                        copy.id = ThemePackManager.newID(); copy.name = "\(pack.name) (mine)"; copy.builtIn = false
                        isNew = true; editing = copy
                    } else { isNew = false; editing = pack }
                } label: { pill(pack.builtIn ? "Customize" : "Edit", "slider.horizontal.3") }
                if !pack.builtIn {
                    Button { confirmDelete = pack } label: { pill("Delete", "trash") }
                }
                if pack.id == ThemePack.danHeng.id {
                    Button {
                        var copy = pack
                        copy.id = ThemePackManager.newID(); copy.name = "Dan Heng · Jade Cloud (mine)"; copy.builtIn = false
                        copy.illustration = .photo; copy.pixelate = true; copy.tagline = ""
                        isNew = true; editing = copy
                    } label: { pill("Add your picture", "photo") }
                }
            }
            .buttonStyle(.plain)
            .lineLimit(1).minimumScaleFactor(0.8)
        }
        .themePanel(active ? Color(red: 1, green: 0.97, blue: 0.86) : .white.opacity(0.88))
    }

    private func pill(_ text: String, _ icon: String, prominent: Bool = false) -> some View {
        Label(text, systemImage: icon).themeFont(14)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(prominent ? Color(red: 0.84, green: 0.76, blue: 0.98) : .white, in: Capsule())
            .overlay(Capsule().strokeBorder(themeInk.opacity(0.45), lineWidth: 1.5))
    }
}

// MARK: - Editor

struct ThemePackEditor: View {
    @State private var pack: ThemePack
    let isNew: Bool
    let done: (ThemePack, Bool) -> Void

    @StateObject private var manager = ThemePackManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var photoFiles = false
    @State private var photoData: Data?
    @State private var photoPreview: UIImage?
    @State private var pixelPreview: UIImage?
    @State private var error: String?

    private var pixelOn: Binding<Bool> {
        Binding(get: { pack.pixelate == true }, set: { pack.pixelate = $0; refreshPixelPreview() })
    }

    /// Preview of the pixel conversion using the current colors (the saved file is rebuilt on Save).
    private func refreshPixelPreview() {
        guard pack.pixelate == true,
              let source = photoData ?? manager.photoData(id: pack.id),
              let png = try? ThemePixelizer.pixelate(source, pack: pack) else { pixelPreview = nil; return }
        pixelPreview = UIImage(data: png)
    }

    init(pack: ThemePack, isNew: Bool, done: @escaping (ThemePack, Bool) -> Void) {
        _pack = State(initialValue: pack)
        self.isNew = isNew
        self.done = done
    }

    private func color(_ keyPath: WritableKeyPath<ThemePack, String>) -> Binding<Color> {
        Binding(get: { Color(themeHex: pack[keyPath: keyPath]) },
                set: { pack[keyPath: keyPath] = $0.themeHexString })
    }

    private func save(apply: Bool) {
        do {
            try manager.save(pack, photo: photoData)
            if apply, let saved = manager.custom.first(where: { $0.id == pack.id }) { manager.apply(saved) }
            done(pack, apply)
        } catch { self.error = error.localizedDescription }
    }

    private func loadPhoto(_ data: Data) {
        do {
            let prepared = try ThemePackManager.preparePhoto(data)
            photoData = prepared
            photoPreview = UIImage(data: prepared)
            pack.illustration = .photo
            error = nil
            refreshPixelPreview()
        } catch { self.error = error.localizedDescription }
    }

    var body: some View {
        Form {
            Section {
                ThemePackPreview(pack: pack, photo: pack.pixelate == true ? pixelPreview : photoPreview)
                    .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
            }
            Section("Name") {
                TextField("Name", text: $pack.name)
                TextField("Short description (optional)", text: $pack.tagline)
            }
            Section {
                Picker("Illustration", selection: $pack.illustration) {
                    ForEach(ThemeIllustration.allCases) { Text($0.label).tag($0) }
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choose photo from Photos", systemImage: "photo.on.rectangle")
                }
                Button { photoFiles = true } label: { Label("Choose image from Files", systemImage: "folder") }
                if pack.illustration == .photo {
                    Toggle("Pixel style", isOn: pixelOn)
                }
                Picker("Widget motif", selection: $pack.widgetMotif) {
                    ForEach(ThemeMotif.allCases) { Text($0.label).tag($0) }
                }
            } header: { Text("Artwork") } footer: {
                Text("Photos are resized to 900 px on this iPhone and saved for the widget. Pixel style converts the picture into 64×64 pixel art in this pack's colors; faces near the top are kept in frame. Nothing is uploaded.")
            }
            Section("Widget colors") {
                ColorPicker("Background", selection: color(\.widgetBackground), supportsOpacity: false)
                ColorPicker("Shortcut tiles", selection: color(\.widgetTile), supportsOpacity: false)
                ColorPicker("Text & icons", selection: color(\.widgetInk), supportsOpacity: false)
                ColorPicker("Frames & motif", selection: color(\.widgetBorder), supportsOpacity: false)
            }
            Section("Keyboard") {
                ColorPicker("Background", selection: color(\.keyboardBackground), supportsOpacity: false)
                ColorPicker("Keys", selection: color(\.keyboardKey), supportsOpacity: false)
                ColorPicker("Letters", selection: color(\.keyboardInk), supportsOpacity: false)
                Picker("Backdrop", selection: $pack.keyboardBackdrop) {
                    ForEach(ThemePack.keyboardBackdrops, id: \.self) { Text($0.capitalized).tag($0) }
                }
                Picker("Font", selection: $pack.keyboardFont) {
                    ForEach(KeyboardFontStore.builtIn, id: \.id) { Text($0.label).tag($0.id) }
                }
            }
            if let error {
                Section { Text(error).foregroundStyle(.red) }
            }
            Section {
                Button("Save & Apply") { save(apply: true) }.bold()
                Button("Save") { save(apply: false) }
            }
        }
        .themeFont(16)
        .navigationTitle(isNew ? "New theme pack" : "Edit theme pack")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        .onAppear {
            if pack.illustration == .photo { photoPreview = ThemePhotoLoader.load(id: pack.id) }
            refreshPixelPreview()
        }
        .onChange(of: pack.widgetInk) { _, _ in refreshPixelPreview() }
        .onChange(of: pack.widgetTile) { _, _ in refreshPixelPreview() }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                defer { photoItem = nil }
                if let data = try? await item.loadTransferable(type: Data.self) { loadPhoto(data) }
                else { error = ThemePackManager.ThemePackError.unreadablePhoto.localizedDescription }
            }
        }
        .fileImporter(isPresented: $photoFiles, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                loadPhoto(try Data(contentsOf: url))
            } catch { self.error = error.localizedDescription }
        }
    }
}
