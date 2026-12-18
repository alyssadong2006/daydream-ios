import UIKit
import ImageIO
import CoreText
import CoreGraphics

// Configurable keyboard: letters / numbers / symbols / emoji favorites.
// Reads appearance from the shared App Group only when Full Access is granted.
// It never performs network calls and only inserts text via textDocumentProxy.

private struct KeyboardConfig {
    var background: UIColor
    var key: UIColor
    var ink: UIColor
    var special: UIColor
    var backdrop: String
    var font: String
    var keySize: CGFloat
    var photo: UIImage? = nil
    var photoStamp: Date? = nil
    var customFontName: String? = nil
    var customFontStamp: Date? = nil
    var customFontProblem: String? = nil

    static let suite = DaydreamAppGroup.identifier

    static func preset(_ name: String) -> (bg: String, key: String, ink: String) {
        switch name {
        case "lavender": return ("EEE8FA", "FFFFFF", "4B3F72")
        case "mint": return ("E3F5EC", "FFFFFF", "28594A")
        case "night": return ("1F1B2E", "3A3452", "F2EEFF")
        default: return ("FFEEF2", "FFFFFF", "6B2F42") // strawberry
        }
    }

    static func color(_ hex: String?) -> UIColor? {
        guard var s = hex?.trimmingCharacters(in: .whitespaces) else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        return UIColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255,
                       blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    static func make(defaults: UserDefaults?) -> KeyboardConfig {
        let d = defaults
        let p = preset(d?.string(forKey: "keyboardTheme") ?? "strawberry")
        let bg = color(d?.string(forKey: "keyboardBackgroundHex")) ?? color(p.bg)!
        let key = color(d?.string(forKey: "keyboardKeyHex")) ?? color(p.key)!
        let ink = color(d?.string(forKey: "keyboardInkHex")) ?? color(p.ink)!
        var backdrop = ["solid", "dots", "checker", "photo"].contains(d?.string(forKey: "keyboardBackdrop") ?? "")
            ? d!.string(forKey: "keyboardBackdrop")! : "solid"
        var photo: UIImage?
        var stamp: Date?
        if backdrop == "photo" {
            if let loaded = loadPhoto() { photo = loaded.0; stamp = loaded.1 } else { backdrop = "solid" }
        }
        var font = ["rounded", "serif", "monospaced", "pixel", "handwritten", "typewriter", "custom"]
            .contains(d?.string(forKey: "keyboardFont") ?? "")
            ? d!.string(forKey: "keyboardFont")! : "rounded"
        var customName: String?
        var customStamp: Date?
        var customProblem: String?
        if font == "custom" {
            switch loadCustomFont(defaults: d) {
            case .success(let r): customName = r.0; customStamp = r.1
            case .failure(let e): customProblem = e.message; font = "rounded"
            }
        }
        var size = CGFloat(d?.double(forKey: "keyboardKeySize") ?? 0)
        if size == 0 { size = 1 }
        size = min(max(size, 0.9), 1.15)
        // Special keys: key color blended toward ink for contrast.
        let special = blend(key, ink, 0.14)
        return KeyboardConfig(background: bg, key: key, ink: ink, special: special,
                              backdrop: backdrop, font: font, keySize: size,
                              photo: photo, photoStamp: stamp,
                              customFontName: customName, customFontStamp: customStamp,
                              customFontProblem: customProblem)
    }

    struct FontProblem: Error { let message: String }
    private static var registeredFont: (path: String, stamp: Date, name: String)?

    /// Local app-group font only (no network). Registers for this process only when the file changed.
    static func loadCustomFont(defaults: UserDefaults?) -> Result<(String, Date), FontProblem> {
        let fail = { Result<(String, Date), FontProblem>.failure(FontProblem(message: $0)) }
        let missing = "Custom font unavailable — using Rounded"
        guard let file = defaults?.string(forKey: "keyboardCustomFontFile"),
              file == "keyboard-custom.ttf" || file == "keyboard-custom.otf",
              let stored = defaults?.string(forKey: "keyboardCustomFontName"), !stored.isEmpty,
              let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: suite)
        else { return fail(missing) }
        let url = dir.appendingPathComponent(file)
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attrs[.type] as? FileAttributeType) == .typeRegular,
              let size = attrs[.size] as? NSNumber, size.intValue >= 12 else { return fail(missing) }
        guard size.intValue <= 5_000_000 else { return fail("Custom font too large (5 MB max) — using Rounded") }
        let stamp = (attrs[.modificationDate] as? Date) ?? .distantPast
        if let r = registeredFont, r.path == url.path, r.stamp == stamp, r.name == stored,
           UIFont(name: stored, size: 12) != nil {
            return .success((stored, stamp))
        }
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count == size.intValue,
              data.count >= 12 else { return fail(missing) }
        let magic = Array(data.prefix(4))
        let ok = magic == [0, 1, 0, 0] || magic == Array("true".utf8) || magic == Array("OTTO".utf8)
        guard ok else { return fail("Custom font file invalid — using Rounded") }
        guard let provider = CGDataProvider(data: data as CFData), let cg = CGFont(provider),
              let ps = cg.postScriptName as String?, ps == stored else {
            return fail("Custom font name mismatch — using Rounded")
        }
        if let r = registeredFont, r.path == url.path {
            CTFontManagerUnregisterFontsForURL(url as CFURL, .process, nil)
        }
        var err: Unmanaged<CFError>?
        let reg = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &err)
        if !reg, let e = err?.takeRetainedValue(), CFErrorGetCode(e) != CTFontManagerError.alreadyRegistered.rawValue {
            return fail("Custom font could not be loaded — using Rounded")
        }
        guard UIFont(name: stored, size: 12) != nil else { return fail("Custom font could not be loaded — using Rounded") }
        registeredFont = (url.path, stamp, stored)
        return .success((stored, stamp))
    }

    /// Reads the app-group JPEG (local file only), downsampled; nil if missing/corrupt.
    static func loadPhoto() -> (UIImage, Date)? {
        guard let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: suite) else { return nil }
        let url = dir.appendingPathComponent("keyboard-background.jpg")
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber, size.intValue > 0, size.intValue <= 4_000_000 else { return nil }
        let date = (attrs[.modificationDate] as? Date) ?? .distantPast
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(src) > 0 else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 1200,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary),
              cg.width > 0, cg.height > 0 else { return nil }
        return (UIImage(cgImage: cg), date)
    }

    static var basic: KeyboardConfig { make(defaults: nil) }

    private static func blend(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(red: ar + (br - ar) * t, green: ag + (bg - ag) * t, blue: ab + (bb - ab) * t, alpha: 1)
    }
}

/// Background drawn with Core Graphics; redrawn only when colors/pattern change or bounds change.
private final class BackdropView: UIView {
    var pattern = "solid" { didSet { setNeedsDisplay() } }
    var base = UIColor.white { didSet { setNeedsDisplay() } }
    var accent = UIColor.black { didSet { setNeedsDisplay() } }
    var photo: UIImage? { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        contentMode = .redraw
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        base.setFill(); ctx.fill(bounds)
        if pattern == "photo", let img = photo, img.size.width > 0, img.size.height > 0 {
            let scale = max(bounds.width / img.size.width, bounds.height / img.size.height)
            let w = img.size.width * scale, h = img.size.height * scale
            img.draw(in: CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h))
            // Legibility tint so keys keep contrast.
            base.withAlphaComponent(0.35).setFill(); ctx.fill(bounds)
            return
        }
        accent.withAlphaComponent(0.10).setFill()
        let step: CGFloat = 16
        switch pattern {
        case "dots":
            var y: CGFloat = step / 2
            var row = 0
            while y < bounds.height + step {
                var x: CGFloat = (row % 2 == 0) ? step / 2 : step
                while x < bounds.width + step {
                    ctx.fillEllipse(in: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
                    x += step
                }
                y += step; row += 1
            }
        case "checker":
            var y: CGFloat = 0
            var r = 0
            while y < bounds.height {
                var x: CGFloat = (r % 2 == 0) ? 0 : step
                while x < bounds.width {
                    ctx.fill(CGRect(x: x, y: y, width: step, height: step))
                    x += step * 2
                }
                y += step; r += 1
            }
        default: break
        }
    }
}

private enum KeyAction {
    case char(String), shift, delete, space, enter, globe, mode(Page)
}

private enum Page { case letters, numbers, symbols, emoji }

private final class KeyButton: UIButton {
    var action: KeyAction = .space
    var isSpecial = false

    // Fill the small visual gaps between keys without changing their layout.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -2.5, dy: -3).contains(point)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 8).cgPath
    }
}

private final class EmojiCell: UICollectionViewCell {
    let symbol = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        symbol.translatesAutoresizingMaskIntoConstraints = false
        symbol.textAlignment = .center
        symbol.font = .systemFont(ofSize: 29)
        symbol.adjustsFontSizeToFitWidth = true
        symbol.minimumScaleFactor = 0.6
        contentView.addSubview(symbol)
        NSLayoutConstraint.activate([
            symbol.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            symbol.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            symbol.topAnchor.constraint(equalTo: contentView.topAnchor),
            symbol.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("Use programmatic emoji cells") }
}

final class KeyboardViewController: UIInputViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    private enum ShiftState { case off, on, caps }

    private var config = KeyboardConfig.basic
    private var page: Page = .letters
    private var shiftState: ShiftState = .off
    private var lastShiftTap = Date.distantPast

    private let backdrop = BackdropView()
    private let content = UIStackView()
    private let statusLabel = UILabel()
    private let suggestionBar = UIStackView()
    private var suggestionButtons: [UIButton] = []
    private var suggestionTimer: Timer?
    private let suggestionQueue = DispatchQueue(label: "Daydream.keyboard.suggestions", qos: .userInitiated)
    private var suggestionWork: DispatchWorkItem?
    private var suggestionGeneration = 0
    private var displayedSuggestionWord: String?
    private var cachedCorrection: (word: String, replacement: String)?
    private var suggestionTopConstraint: NSLayoutConstraint?
    private var emojiGrid: UICollectionView?
    private var emojiEntries: [EmojiCatalog.Entry] = []
    private var selectedEmojiCategory: String?
    private var categoryButtons: [UIButton] = []
    private var heightConstraint: NSLayoutConstraint?
    private var contentTopConstraint: NSLayoutConstraint?
    private var statusInset: CGFloat = 0
    private var letterKeys: [KeyButton] = []
    private var activeKeys: [KeyButton] = []
    private var shiftKey: KeyButton?
    private var repeatTimer: Timer?
    private var repeatDelay: Timer?
    private let keyPopup = UIView()
    private let popupLabel = UILabel()
    private weak var popupOwner: UIView?

    // MARK: lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(backdrop)
        content.axis = .vertical
        content.spacing = 8
        content.distribution = .fillEqually
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        statusLabel.textAlignment = .center
        statusLabel.adjustsFontSizeToFitWidth = true
        statusLabel.minimumScaleFactor = 0.8
        statusLabel.isHidden = true
        view.addSubview(statusLabel)
        suggestionBar.axis = .horizontal
        suggestionBar.distribution = .fillEqually
        suggestionBar.spacing = 3
        suggestionBar.translatesAutoresizingMaskIntoConstraints = false
        for index in 0..<3 {
            let button = UIButton(type: .custom)
            button.tag = index
            button.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.7
            button.layer.cornerRadius = 7
            button.addTarget(self, action: #selector(chooseSuggestion(_:)), for: .touchUpInside)
            button.isHidden = true
            suggestionButtons.append(button)
            suggestionBar.addArrangedSubview(button)
        }
        view.addSubview(suggestionBar)
        keyPopup.backgroundColor = config.key
        keyPopup.layer.cornerRadius = 10
        keyPopup.layer.borderWidth = 1.5
        keyPopup.layer.shadowColor = UIColor.black.cgColor
        keyPopup.layer.shadowOpacity = 0.2
        keyPopup.layer.shadowRadius = 3
        keyPopup.layer.shadowOffset = CGSize(width: 0, height: 2)
        keyPopup.isUserInteractionEnabled = false
        keyPopup.isAccessibilityElement = false
        keyPopup.isHidden = true
        popupLabel.textAlignment = .center
        popupLabel.adjustsFontSizeToFitWidth = true
        popupLabel.minimumScaleFactor = 0.65
        keyPopup.addSubview(popupLabel)
        view.addSubview(keyPopup)
        let guide = view.layoutMarginsGuide
        let topConstraint = content.topAnchor.constraint(equalTo: guide.topAnchor)
        contentTopConstraint = topConstraint
        let suggestionTop = suggestionBar.topAnchor.constraint(equalTo: guide.topAnchor)
        suggestionTopConstraint = suggestionTop
        view.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 4, bottom: 6, trailing: 4)
        let h = view.heightAnchor.constraint(equalToConstant: Self.height(for: 1))
        h.priority = UILayoutPriority(999)
        heightConstraint = h
        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: view.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topConstraint,
            content.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            statusLabel.topAnchor.constraint(equalTo: guide.topAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 4),
            statusLabel.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -4),
            statusLabel.heightAnchor.constraint(equalToConstant: 19),
            suggestionTop,
            suggestionBar.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            suggestionBar.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            suggestionBar.heightAnchor.constraint(equalToConstant: 27),
            content.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            h
        ])
        applyConfig()
        rebuild()
        DispatchQueue.global(qos: .utility).async {
            _ = EmojiCatalog.categories // parse the bundled catalog before the emoji page opens
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let grid = emojiGrid, grid.bounds.width > 0,
              let flow = grid.collectionViewLayout as? UICollectionViewFlowLayout else { return }
        let columns = max(6, min(8, Int(grid.bounds.width / 44)))
        let width = floor((grid.bounds.width - CGFloat(columns - 1) * 2) / CGFloat(columns))
        let size = CGSize(width: max(width, 32), height: max(38, width + 1))
        if flow.itemSize != size {
            flow.itemSize = size
            flow.invalidateLayout()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadConfig()
        NotificationCenter.default.removeObserver(self, name: UserDefaults.didChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged),
                                               name: UserDefaults.didChangeNotification, object: nil)
    }

    @objc private func settingsChanged() {
        // Debounced; no polling.
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(loadConfigNow), object: nil)
        perform(#selector(loadConfigNow), with: nil, afterDelay: 0.3)
    }

    @objc private func loadConfigNow() { loadConfig() }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self, name: UserDefaults.didChangeNotification, object: nil)
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        stopRepeat()
        hideKeyPopup()
        suggestionTimer?.invalidate(); suggestionTimer = nil
        suggestionWork?.cancel(); suggestionWork = nil
        suggestionGeneration += 1
        cachedCorrection = nil
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        scheduleSuggestions()
    }

    private static func height(for size: CGFloat) -> CGFloat { 4 * 46 * size + 3 * 8 + 14 }

    // MARK: config

    private func loadConfig() {
        let new: KeyboardConfig
        let note: String?
        if !hasFullAccess {
            new = .basic
            note = "Theme preview only — enable Allow Full Access in Settings"
        } else if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: KeyboardConfig.suite) == nil {
            new = .basic
            note = "Theme sharing unavailable — check App Group signing"
        } else if let defaults = UserDefaults(suiteName: KeyboardConfig.suite) {
            new = KeyboardConfig.make(defaults: defaults)
            note = defaults.string(forKey: "keyboardBackdrop") == "photo" && new.photo == nil
                ? "Photo unavailable — switch keyboards and try again" : new.customFontProblem
        } else {
            new = .basic
            note = "Theme sharing unavailable — check App Group signing"
        }
        statusLabel.text = note
        statusLabel.textColor = new.ink
        statusLabel.isHidden = note == nil
        statusInset = note == nil ? 0 : 23
        applyConfig(new)
        updateInsets()
        scheduleSuggestions()
    }

    private func applyConfig(_ new: KeyboardConfig? = nil) {
        let old = config
        if let new { config = new }
        backdrop.base = config.background
        backdrop.accent = config.ink
        backdrop.photo = config.photo
        backdrop.pattern = config.backdrop
        for button in suggestionButtons {
            button.backgroundColor = config.special
            button.setTitleColor(config.ink, for: .normal)
        }
        keyPopup.backgroundColor = config.key
        keyPopup.layer.borderColor = config.ink.cgColor
        popupLabel.textColor = config.ink
        updateInsets()
        // Rebuild only when appearance actually changed.
        if new != nil, isViewLoaded, !Self.same(old, config) { rebuild() }
    }

    private func updateInsets() {
        let suggestionInset: CGFloat = page == .letters ? 32 : 0
        suggestionBar.isHidden = page != .letters
        suggestionTopConstraint?.constant = statusInset
        contentTopConstraint?.constant = statusInset + suggestionInset
        heightConstraint?.constant = Self.height(for: config.keySize) + statusInset + suggestionInset
    }

    private static func same(_ a: KeyboardConfig, _ b: KeyboardConfig) -> Bool {
        a.background == b.background && a.key == b.key && a.ink == b.ink
            && a.font == b.font && a.keySize == b.keySize && a.backdrop == b.backdrop
            && a.photoStamp == b.photoStamp
            && a.customFontName == b.customFontName && a.customFontStamp == b.customFontStamp
    }

    private func font(size: CGFloat, weight: UIFont.Weight = .medium) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        switch config.font {
        case "serif":
            if let d = base.fontDescriptor.withDesign(.serif) { return UIFont(descriptor: d, size: size) }
        case "monospaced":
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        case "handwritten":
            for n in ["Noteworthy-Light", "ChalkboardSE-Regular", "MarkerFelt-Thin"] {
                if let f = UIFont(name: n, size: size) { return f }
            }
        case "typewriter":
            for n in ["AmericanTypewriter", "Courier"] {
                if let f = UIFont(name: n, size: size) { return f }
            }
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        case "custom":
            if let n = config.customFontName, let f = UIFont(name: n, size: size) { return f }
        case "pixel":
            for n in ["PixelifySans-Regular", "PixelifySans", "Pixelify Sans", "PixelifySans-Medium"] {
                if let f = UIFont(name: n, size: size) { return f }
            }
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        default:
            if let d = base.fontDescriptor.withDesign(.rounded) { return UIFont(descriptor: d, size: size) }
        }
        return base
    }

    // MARK: building (on page/config change only)

    private func rebuild() {
        stopRepeat()
        hideKeyPopup()
        emojiGrid = nil
        content.distribution = page == .emoji ? .fill : .fillEqually
        updateInsets()
        content.arrangedSubviews.forEach { content.removeArrangedSubview($0); $0.removeFromSuperview() }
        letterKeys = []
        activeKeys = []
        shiftKey = nil
        switch page {
        case .letters:
            addRow(chars: Array("qwertyuiop").map(String.init), collectLetters: true)
            addRow(chars: Array("asdfghjkl").map(String.init), inset: true, collectLetters: true)
            let r3 = makeRow()
            let shift = makeKey("⇧", .shift, special: true)
            shiftKey = shift
            var items: [(UIView, CGFloat)] = [(shift, 1.4)]
            for c in "zxcvbnm" { let k = makeKey(String(c), .char(String(c))); letterKeys.append(k); items.append((k, 1)) }
            items.append((makeKey("⌫", .delete, special: true), 1.4))
            layout(r3, items); content.addArrangedSubview(r3)
            updateLetterTitles()
        case .numbers:
            addRow(chars: Array("1234567890").map(String.init))
            addRow(chars: ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""])
            addPunctRow(toggle: ("#+=", .symbols), chars: [".", ",", "?", "!", "'"])
        case .symbols:
            addRow(chars: ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="])
            addRow(chars: ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"])
            addPunctRow(toggle: ("123", .numbers), chars: [".", ",", "?", "!", "'"])
        case .emoji:
            emojiEntries = EmojiCatalog.entries(in: selectedEmojiCategory)
            let categories = makeEmojiCategoryBar()
            categories.heightAnchor.constraint(equalToConstant: 32).isActive = true
            content.addArrangedSubview(categories)
            let flow = UICollectionViewFlowLayout()
            flow.minimumLineSpacing = 2
            flow.minimumInteritemSpacing = 2
            flow.itemSize = CGSize(width: 44, height: 44)
            let grid = UICollectionView(frame: .zero, collectionViewLayout: flow)
            grid.backgroundColor = .clear
            grid.dataSource = self
            grid.delegate = self
            grid.register(EmojiCell.self, forCellWithReuseIdentifier: "Emoji")
            grid.showsVerticalScrollIndicator = true
            grid.keyboardDismissMode = .none
            if emojiEntries.isEmpty {
                let label = UILabel()
                label.text = "Emoji catalog unavailable — reinstall Daydream"
                label.textAlignment = .center
                label.textColor = config.ink
                label.font = .systemFont(ofSize: 13)
                grid.backgroundView = label
            }
            emojiGrid = grid
            content.addArrangedSubview(grid)
            let row = makeRow()
            var items: [(UIView, CGFloat)] = [(makeKey("ABC", .mode(.letters), special: true), 1.4)]
            if needsInputModeSwitchKey { items.append((makeKey("🌐", .globe, special: true), 1)) }
            items.append((makeKey("space", .space), 3.5))
            items.append((makeKey("⌫", .delete, special: true), 1.4))
            layout(row, items)
            row.heightAnchor.constraint(equalToConstant: 44 * config.keySize).isActive = true
            content.addArrangedSubview(row)
            return
        }
        addBottomRow()
    }

    private func makeEmojiCategoryBar() -> UIScrollView {
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        ])
        categoryButtons = []
        for (index, category) in (["All"] + EmojiCatalog.categories).enumerated() {
            let button = UIButton(type: .custom)
            button.tag = index
            button.setTitle(Self.categorySymbol(category), for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 21)
            button.accessibilityLabel = category == "All" ? "All emojis" : category
            button.layer.cornerRadius = 6
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.addTarget(self, action: #selector(selectEmojiCategory(_:)), for: .touchUpInside)
            stack.addArrangedSubview(button)
            categoryButtons.append(button)
        }
        updateCategorySelection()
        return scroll
    }

    private static func categorySymbol(_ category: String) -> String {
        switch category {
        case "All": return "All"
        case "Smileys & Emotion": return "😀"
        case "People & Body": return "👋"
        case "Animals & Nature": return "🐾"
        case "Food & Drink": return "🍓"
        case "Travel & Places": return "🚀"
        case "Activities": return "⚽️"
        case "Objects": return "💡"
        case "Symbols": return "🔣"
        case "Flags": return "🏳️"
        default: return "•"
        }
    }

    private func updateCategorySelection() {
        for button in categoryButtons {
            let category = button.tag == 0 ? nil : EmojiCatalog.categories[button.tag - 1]
            let selected = category == selectedEmojiCategory
            button.backgroundColor = selected ? config.key : config.special
            button.setTitleColor(config.ink, for: .normal)
            button.accessibilityTraits = selected ? [.button, .selected] : .button
        }
    }

    @objc private func selectEmojiCategory(_ button: UIButton) {
        selectedEmojiCategory = button.tag == 0 ? nil : EmojiCatalog.categories[button.tag - 1]
        emojiEntries = EmojiCatalog.entries(in: selectedEmojiCategory)
        updateCategorySelection()
        emojiGrid?.reloadData()
        emojiGrid?.setContentOffset(.zero, animated: false)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        emojiEntries.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "Emoji", for: indexPath) as! EmojiCell
        let entry = emojiEntries[indexPath.item]
        cell.symbol.text = entry.emoji
        cell.isAccessibilityElement = true
        cell.accessibilityLabel = entry.name
        cell.accessibilityTraits = .keyboardKey
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didHighlightItemAt indexPath: IndexPath) {
        guard indexPath.item < emojiEntries.count, let cell = collectionView.cellForItem(at: indexPath) else { return }
        showKeyPopup(emojiEntries[indexPath.item].emoji, above: cell)
    }

    func collectionView(_ collectionView: UICollectionView, didUnhighlightItemAt indexPath: IndexPath) {
        if let cell = collectionView.cellForItem(at: indexPath), popupOwner === cell { hideKeyPopup() }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.item < emojiEntries.count else { return }
        hideKeyPopup()
        textDocumentProxy.insertText(emojiEntries[indexPath.item].emoji)
        collectionView.deselectItem(at: indexPath, animated: false)
    }

    private func makeRow() -> UIStackView {
        let r = UIStackView()
        r.axis = .horizontal
        r.spacing = 5
        r.distribution = .fill
        r.alignment = .fill
        return r
    }

    /// Sizes items by weight relative to the first item; one set of constraints per rebuild.
    private func layout(_ row: UIStackView, _ items: [(UIView, CGFloat)]) {
        guard let first = items.first else { return }
        for (v, w) in items {
            row.addArrangedSubview(v)
            if v !== first.0 {
                v.widthAnchor.constraint(equalTo: first.0.widthAnchor, multiplier: w / first.1).isActive = true
            }
        }
    }

    private func addRow(chars: [String], inset: Bool = false, collectLetters: Bool = false) {
        let row = makeRow()
        var items: [(UIView, CGFloat)] = []
        if inset { items.append((spacer(), 0.5)) }
        for c in chars {
            let k = makeKey(c, .char(c))
            if collectLetters { letterKeys.append(k) }
            items.append((k, 1))
        }
        if inset { items.append((spacer(), 0.5)) }
        layout(row, items)
        content.addArrangedSubview(row)
    }

    private func addPunctRow(toggle: (String, Page), chars: [String]) {
        let row = makeRow()
        var items: [(UIView, CGFloat)] = [(makeKey(toggle.0, .mode(toggle.1), special: true), 1.4)]
        for c in chars { items.append((makeKey(c, .char(c)), 1.2)) }
        items.append((makeKey("⌫", .delete, special: true), 1.4))
        layout(row, items)
        content.addArrangedSubview(row)
    }

    private func addBottomRow() {
        let row = makeRow()
        var items: [(UIView, CGFloat)] = []
        let modeTitle = page == .letters ? "123" : "ABC"
        items.append((makeKey(modeTitle, .mode(page == .letters ? .numbers : .letters), special: true), 1.3))
        items.append((makeKey("😀", .mode(.emoji), special: true), 1))
        if needsInputModeSwitchKey { items.append((makeKey("🌐", .globe, special: true), 1)) }
        items.append((makeKey("space", .space), 4))
        if page == .letters {
            items.append((makeKey(".", .char(".")), 1))
        }
        items.append((makeKey("return", .enter, special: true), 1.7))
        layout(row, items)
        content.addArrangedSubview(row)
    }

    private func spacer() -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        return v
    }

    private func makeKey(_ title: String, _ action: KeyAction, special: Bool = false, emoji: Bool = false) -> KeyButton {
        let b = KeyButton(type: .custom)
        b.action = action
        b.isSpecial = special
        activeKeys.append(b)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = emoji ? .systemFont(ofSize: 28) : font(size: title.count > 1 ? 15 : 22)
        b.titleLabel?.adjustsFontSizeToFitWidth = true
        b.titleLabel?.minimumScaleFactor = 0.6
        b.setTitleColor(config.ink, for: .normal)
        b.backgroundColor = emoji ? .clear : (special ? config.special : config.key)
        b.layer.cornerRadius = 8
        b.layer.cornerCurve = .continuous
        if !emoji {
            b.layer.shadowColor = config.ink.cgColor
            b.layer.shadowOpacity = 0.18
            b.layer.shadowOffset = CGSize(width: 0, height: 1)
            b.layer.shadowRadius = 0.5
        }
        b.isAccessibilityElement = true
        b.accessibilityLabel = Self.accessibilityName(title, action)
        b.accessibilityTraits = .keyboardKey
        if case .delete = action {
            b.addTarget(self, action: #selector(deleteDown), for: .touchDown)
            b.addTarget(self, action: #selector(stopRepeatAction), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        } else if case .globe = action {
            b.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        } else if case .char = action {
            b.addTarget(self, action: #selector(characterReleased(_:for:)), for: [.touchUpInside, .touchUpOutside])
            b.addTarget(self, action: #selector(trackCharacterDrag(_:for:)), for: [.touchDragInside, .touchDragOutside])
        } else {
            b.addTarget(self, action: #selector(tap(_:)), for: .touchUpInside)
        }
        b.addTarget(self, action: #selector(pressDown(_:)), for: [.touchDown, .touchDragEnter])
        b.addTarget(self, action: #selector(pressUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        return b
    }

    private static func accessibilityName(_ title: String, _ action: KeyAction) -> String {
        switch action {
        case .shift: return "Shift"
        case .delete: return "Delete"
        case .space: return "Space"
        case .enter: return "Return"
        case .globe: return "Next keyboard"
        case .mode(let p):
            switch p {
            case .letters: return "Letters"
            case .numbers: return "Numbers"
            case .symbols: return "Symbols"
            case .emoji: return "Unicode emoji picker"
            }
        case .char: return title
        }
    }

    // MARK: actions

    @objc private func pressDown(_ s: KeyButton) {
        if s.backgroundColor == .clear { s.alpha = 0.5 } else if !s.isSpecial { s.backgroundColor = config.special }
        if case .char(let text) = s.action { showKeyPopup(text, above: s) }
    }

    @objc private func pressUp(_ s: KeyButton) {
        s.alpha = 1
        if s.backgroundColor != .clear { s.backgroundColor = s.isSpecial ? config.special : config.key }
        if popupOwner === s { hideKeyPopup() }
    }

    private func showKeyPopup(_ text: String, above key: UIView) {
        hideKeyPopup()
        let rect = key.convert(key.bounds, to: view)
        let width = max(48, rect.width + 16)
        let height: CGFloat = 48
        let x = min(max(rect.midX - width / 2, 4), max(4, view.bounds.width - width - 4))
        let y = max(0, rect.minY - height + 7)
        keyPopup.frame = CGRect(x: x, y: y, width: width, height: height)
        keyPopup.layer.shadowPath = UIBezierPath(roundedRect: keyPopup.bounds, cornerRadius: 10).cgPath
        popupLabel.frame = keyPopup.bounds.insetBy(dx: 3, dy: 2)
        popupLabel.text = text
        popupLabel.font = page == .emoji ? .systemFont(ofSize: 29) : font(size: 31)
        keyPopup.isHidden = false
        view.bringSubviewToFront(keyPopup)
        popupOwner = key
    }

    private func hideKeyPopup() {
        keyPopup.isHidden = true
        popupOwner = nil
    }

    private func characterKey(at point: CGPoint) -> KeyButton? {
        guard view.bounds.contains(point) else { return nil }
        let characters = activeKeys.filter { if case .char = $0.action { return true }; return false }
        // Prefer the actual visible key under the finger before tolerating a small gap.
        if let key = characters.first(where: { $0.convert($0.bounds, to: view).contains(point) }) { return key }
        return characters.filter { $0.convert($0.bounds, to: view).insetBy(dx: -6, dy: -6).contains(point) }
            .min { a, b in
                let ar = a.convert(a.bounds, to: view), br = b.convert(b.bounds, to: view)
                return hypot(ar.midX - point.x, ar.midY - point.y) < hypot(br.midX - point.x, br.midY - point.y)
            }
    }

    private func releasedPoint(for sender: KeyButton, event: UIEvent?) -> CGPoint? {
        event?.allTouches?.first(where: { $0.view === sender })?.location(in: view)
    }

    @objc private func trackCharacterDrag(_ sender: KeyButton, for event: UIEvent) {
        guard let point = releasedPoint(for: sender, event: event), let key = characterKey(at: point),
              popupOwner !== key, case .char(let text) = key.action else { return }
        showKeyPopup(text, above: key)
    }

    @objc private func characterReleased(_ sender: KeyButton, for event: UIEvent?) {
        defer { hideKeyPopup() }
        guard let event else {
            tap(sender) // accessibility activation may not include a touch event
            return
        }
        guard let point = releasedPoint(for: sender, event: event) else { return }
        guard let key = characterKey(at: point) else { return }
        tap(key)
    }

    @objc private func tap(_ s: KeyButton) {
        switch s.action {
        case .char(let c):
            textDocumentProxy.insertText(c)
            if page == .letters, shiftState == .on { shiftState = .off; updateLetterTitles() }
            scheduleSuggestions()
        case .shift:
            let now = Date()
            if now.timeIntervalSince(lastShiftTap) < 0.35 { shiftState = .caps }
            else { shiftState = (shiftState == .off) ? .on : .off }
            lastShiftTap = now
            updateLetterTitles()
        case .space:
            applyAutocorrectionIfNeeded()
            textDocumentProxy.insertText(" ")
            scheduleSuggestions()
        case .enter: textDocumentProxy.insertText("\n"); scheduleSuggestions()
        case .delete: textDocumentProxy.deleteBackward(); scheduleSuggestions()
        case .mode(let p): page = p; rebuild(); scheduleSuggestions()
        case .globe: break
        }
    }

    @objc private func deleteDown() {
        textDocumentProxy.deleteBackward()
        scheduleSuggestions()
        stopRepeat()
        repeatDelay = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in
                self?.textDocumentProxy.deleteBackward()
                self?.scheduleSuggestions()
            }
        }
    }

    @objc private func stopRepeatAction() { stopRepeat() }

    private func stopRepeat() {
        repeatDelay?.invalidate(); repeatDelay = nil
        repeatTimer?.invalidate(); repeatTimer = nil
    }

    private func scheduleSuggestions() {
        suggestionTimer?.invalidate()
        suggestionWork?.cancel()
        suggestionGeneration += 1
        cachedCorrection = nil
        displayedSuggestionWord = nil
        guard page == .letters else { return }
        let generation = suggestionGeneration
        suggestionTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: false) { [weak self] _ in
            self?.refreshSuggestions(generation: generation)
        }
    }

    private func refreshSuggestions(generation: Int) {
        guard page == .letters, generation == suggestionGeneration else { return }
        let context = textDocumentProxy.documentContextBeforeInput ?? ""
        guard let word = KeyboardSuggestions.currentWord(in: context),
              KeyboardSuggestions.isEligible(word), canCorrectText else {
            showSuggestionPlaceholder()
            return
        }
        // UITextChecker can be expensive: work on a serial background queue, never in a key tap.
        let work = DispatchWorkItem { [weak self] in
            let candidates = KeyboardSuggestions.candidates(for: word, language: "en_US")
            let correction = KeyboardSuggestions.correction(for: word, language: "en_US")
            DispatchQueue.main.async { [weak self] in
                guard let self, self.page == .letters, self.suggestionGeneration == generation,
                      self.textDocumentProxy.documentContextBeforeInput == context else { return }
                self.cachedCorrection = correction.map { (word: word, replacement: $0) }
                self.displayedSuggestionWord = word
                var choices = [word]
                for candidate in candidates where !choices.contains(where: { $0.caseInsensitiveCompare(candidate) == .orderedSame }) {
                    choices.append(candidate)
                    if choices.count == self.suggestionButtons.count { break }
                }
                for (index, button) in self.suggestionButtons.enumerated() {
                    let value = index < choices.count ? choices[index] : nil
                    button.isHidden = value == nil
                    button.isEnabled = value != nil
                    button.setTitle(value, for: .normal)
                    button.accessibilityLabel = value.map { "Use suggestion \($0)" }
                }
            }
        }
        suggestionWork = work
        suggestionQueue.async(execute: work)
    }

    private func showSuggestionPlaceholder() {
        displayedSuggestionWord = nil
        cachedCorrection = nil
        for (index, button) in suggestionButtons.enumerated() {
            button.isHidden = index != 0
            button.isEnabled = false
            button.setTitle(index == 0 ? "Type for suggestions" : nil, for: .normal)
        }
    }

    private var canCorrectText: Bool {
        guard textDocumentProxy.autocorrectionType != .no else { return false }
        switch textDocumentProxy.keyboardType {
        case .URL, .emailAddress, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad:
            return false
        default:
            return true
        }
    }

    private func replaceCurrentWord(_ original: String, with replacement: String) {
        for _ in original { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(replacement)
    }

    private func applyAutocorrectionIfNeeded() {
        guard page == .letters, canCorrectText,
              let context = textDocumentProxy.documentContextBeforeInput,
              let word = KeyboardSuggestions.currentWord(in: context),
              KeyboardSuggestions.isEligible(word) else { return }
        let beforeWord = context.dropLast(word.count)
        if let preceding = beforeWord.last,
           !preceding.isWhitespace && !"([{'\"“‘".contains(preceding) { return }
        // Never run a spelling check in a key handler. If a fast typist beats the
        // background result, insert the space normally rather than delaying typing.
        if let cachedCorrection, cachedCorrection.word == word {
            replaceCurrentWord(word, with: cachedCorrection.replacement)
        }
    }

    @objc private func chooseSuggestion(_ button: UIButton) {
        guard let suggestion = button.title(for: .normal), button.isEnabled,
              let context = textDocumentProxy.documentContextBeforeInput,
              let word = KeyboardSuggestions.currentWord(in: context),
              word == displayedSuggestionWord else { return }
        replaceCurrentWord(word, with: suggestion)
        textDocumentProxy.insertText(" ")
        scheduleSuggestions()
    }

    private func updateLetterTitles() {
        let upper = shiftState != .off
        for k in letterKeys {
            if case .char(let c) = k.action {
                let base = c.lowercased()
                let t = upper ? base.uppercased() : base
                k.action = .char(t)
                k.setTitle(t, for: .normal)
                k.accessibilityLabel = t
            }
        }
        shiftKey?.setTitle(shiftState == .caps ? "⇪" : (shiftState == .on ? "⬆︎" : "⇧"), for: .normal)
        shiftKey?.accessibilityValue = shiftState == .off ? "off" : (shiftState == .on ? "on" : "caps lock")
    }
}
