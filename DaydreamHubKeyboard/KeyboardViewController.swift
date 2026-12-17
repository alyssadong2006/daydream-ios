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

    static let suite = "group.com.alyssa.DaydreamHub"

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
}

final class KeyboardViewController: UIInputViewController {
    private enum ShiftState { case off, on, caps }

    private var config = KeyboardConfig.basic
    private var page: Page = .letters
    private var shiftState: ShiftState = .off
    private var lastShiftTap = Date.distantPast

    private let backdrop = BackdropView()
    private let content = UIStackView()
    private let statusLabel = UILabel()
    private var heightConstraint: NSLayoutConstraint?
    private var contentTopConstraint: NSLayoutConstraint?
    private var statusInset: CGFloat = 0
    private var letterKeys: [KeyButton] = []
    private var shiftKey: KeyButton?
    private var repeatTimer: Timer?
    private var repeatDelay: Timer?

    private let emojis = ["😀","😂","🥹","😍","🥰","😘","😎","🤩",
                          "🥳","😭","😴","🤔","🙌","👏","👍","🙏",
                          "💖","✨","🔥","🌸","🍓","🍵","🌈","☁️",
                          "🎀","🐱","🐶","🦋","🌙","⭐️","🎉","💌"]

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
        let guide = view.layoutMarginsGuide
        let topConstraint = content.topAnchor.constraint(equalTo: guide.topAnchor)
        contentTopConstraint = topConstraint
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
            content.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            h
        ])
        applyConfig()
        rebuild()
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
        contentTopConstraint?.constant = statusInset
        applyConfig(new)
    }

    private func applyConfig(_ new: KeyboardConfig? = nil) {
        let old = config
        if let new { config = new }
        backdrop.base = config.background
        backdrop.accent = config.ink
        backdrop.photo = config.photo
        backdrop.pattern = config.backdrop
        heightConstraint?.constant = Self.height(for: config.keySize) + statusInset
        // Rebuild only when appearance actually changed.
        if new != nil, isViewLoaded, !Self.same(old, config) { rebuild() }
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
        content.arrangedSubviews.forEach { content.removeArrangedSubview($0); $0.removeFromSuperview() }
        letterKeys = []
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
            for r in 0..<3 {
                let row = makeRow()
                let items = emojis[(r * 8)..<(r * 8 + 8)].map { (makeKey($0, .char($0), emoji: true) as UIView, CGFloat(1)) }
                layout(row, items); content.addArrangedSubview(row)
            }
            let row = makeRow()
            layout(row, [(makeKey("Back ABC", .mode(.letters), special: true), 2),
                         (makeKey("space", .space), 4),
                         (makeKey("⌫", .delete, special: true), 1.4)])
            content.addArrangedSubview(row)
            return
        }
        addBottomRow()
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
        items.append((makeKey("☺︎", .mode(.emoji), special: true), 1))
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
            case .emoji: return "Emoji favorites"
            }
        case .char: return title
        }
    }

    // MARK: actions

    @objc private func pressDown(_ s: KeyButton) {
        if s.backgroundColor == .clear { s.alpha = 0.5 } else if !s.isSpecial { s.backgroundColor = config.special }
    }

    @objc private func pressUp(_ s: KeyButton) {
        s.alpha = 1
        if s.backgroundColor != .clear { s.backgroundColor = s.isSpecial ? config.special : config.key }
    }

    @objc private func tap(_ s: KeyButton) {
        switch s.action {
        case .char(let c):
            textDocumentProxy.insertText(c)
            if page == .letters, shiftState == .on { shiftState = .off; updateLetterTitles() }
        case .shift:
            let now = Date()
            if now.timeIntervalSince(lastShiftTap) < 0.35 { shiftState = .caps }
            else { shiftState = (shiftState == .off) ? .on : .off }
            lastShiftTap = now
            updateLetterTitles()
        case .space: textDocumentProxy.insertText(" ")
        case .enter: textDocumentProxy.insertText("\n")
        case .delete: textDocumentProxy.deleteBackward()
        case .mode(let p): page = p; rebuild()
        case .globe: break
        }
    }

    @objc private func deleteDown() {
        textDocumentProxy.deleteBackward()
        stopRepeat()
        repeatDelay = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in
                self?.textDocumentProxy.deleteBackward()
            }
        }
    }

    @objc private func stopRepeatAction() { stopRepeat() }

    private func stopRepeat() {
        repeatDelay?.invalidate(); repeatDelay = nil
        repeatTimer?.invalidate(); repeatTimer = nil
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
