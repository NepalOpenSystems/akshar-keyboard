import UIKit

/// How one key looks. The touches are handled by `KeysView`.
final class KeyCap: UIView {
    let key: Key
    private let label = UILabel()
    private let hint = UILabel()
    private let image = UIImageView()
    private let face = UIView()
    var onActivate: () -> Void = {}

    struct Style: Equatable {
        var shift = Shift.off
        var space = ""
        var enter = UIReturnKeyType.default
    }

    init(_ key: Key) {
        self.key = key
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        face.layer.cornerCurve = .continuous
        face.layer.cornerRadius = 8
        face.layer.shadowColor = UIColor.black.cgColor
        face.layer.shadowOpacity = 0.18
        face.layer.shadowOffset = CGSize(width: 0, height: 1)
        face.layer.shadowRadius = 0.5
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        hint.font = .systemFont(ofSize: 10)
        hint.textColor = Palette.faint
        image.contentMode = .center
        for view in [face, label, image, hint] { addSubview(view) }
        if case .sign(_, let hold?) = key { hint.text = hold }
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        face.backgroundColor = normal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    private var isEnter: Bool { key == .enter }

    private var isSpecial: Bool {
        switch key {
        case .shift, .delete, .page, .globe: true
        default: false
        }
    }

    private var normal: UIColor { isEnter ? Palette.accent : isSpecial ? Palette.special : Palette.key }

    var isPressed = false {
        didSet {
            let pressed = isEnter ? Palette.accentPressed : isSpecial ? Palette.key : Palette.pressed
            // Keys answer at once and let go softly.
            UIView.animate(withDuration: isPressed ? 0 : 0.22, delay: 0, options: [.allowUserInteraction]) {
                self.face.backgroundColor = self.isPressed ? pressed : self.normal
            }
        }
    }

    func show(_ style: Style) {
        label.textColor = Palette.text
        image.tintColor = isEnter ? Palette.onAccent : Palette.text
        switch key {
        case .sign(let text, _):
            let isLetter = text.unicodeScalars.allSatisfy(\.isEnglishLetter)
            label.text = isLetter && style.shift != .off ? text.uppercased() : text
            label.font = .systemFont(ofSize: isLetter ? 23 : 21)
            accessibilityLabel = label.text
        case .page(let page):
            label.text = page == .letters ? "ABC" : page == .signs ? "#+=" : "123"
            label.font = .systemFont(ofSize: 16)
            accessibilityLabel =
                page == .letters ? String(localized: "Letters") : String(localized: "Numbers and signs")
        case .space:
            label.text = style.space
            label.font = .systemFont(ofSize: 14)
            label.textColor = Palette.faint
            accessibilityLabel = String(localized: "Space")
        case .shift:
            let name = style.shift == .locked ? "capslock.fill" : style.shift == .once ? "shift.fill" : "shift"
            set(name, String(localized: "Capital letters"))
            accessibilityTraits = style.shift == .off ? .keyboardKey : [.keyboardKey, .selected]
        case .delete: set("delete.left", String(localized: "Delete"))
        case .globe: set("globe", String(localized: "Next keyboard"))
        case .enter:
            switch style.enter {
            case .search, .google, .yahoo: set("magnifyingglass", String(localized: "Search"))
            case .send: set("arrow.up", String(localized: "Send"))
            case .done: set("checkmark", String(localized: "Done"))
            case .go, .join, .route, .next, .continue: set("arrow.right", String(localized: "Go"))
            default: set("return.left", String(localized: "New line"))
            }
        }
    }

    private func set(_ name: String, _ words: String) {
        let configuration = UIImage.SymbolConfiguration(pointSize: 18, weight: isEnter ? .semibold : .regular)
        image.image = UIImage(systemName: name, withConfiguration: configuration)
        accessibilityLabel = words
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = bounds.insetBy(dx: 3, dy: bounds.height > 46 ? 5.5 : 3)
        face.frame = inset
        face.layer.shadowPath = UIBezierPath(roundedRect: face.bounds, cornerRadius: 8).cgPath
        label.frame = inset.insetBy(dx: 2, dy: 0)
        image.frame = inset
        hint.sizeToFit()
        hint.frame.origin = CGPoint(x: inset.maxX - hint.bounds.width - 3, y: inset.minY + 1)
    }

    override func accessibilityActivate() -> Bool {
        onActivate()
        return true
    }
}

enum Shift {
    case off, once, locked
}

/// The large letter above a pressed key.
final class Balloon: UIView {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = Palette.key
        layer.cornerCurve = .continuous
        layer.cornerRadius = 12
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowOffset = CGSize(width: 0, height: 3)
        layer.shadowRadius = 8
        label.font = .systemFont(ofSize: 30)
        label.textAlignment = .center
        label.textColor = Palette.text
        addSubview(label)
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds
    }

    func show(_ text: String, over key: CGRect, in bounds: CGRect, isHeld: Bool = false) {
        label.text = text
        label.textColor = isHeld ? Palette.onAccent : Palette.text
        backgroundColor = isHeld ? Palette.accent : Palette.key
        let size = CGSize(width: max(key.width + 14, 46), height: 50)
        transform = .identity
        let x = min(max(key.midX - size.width / 2, 2), bounds.width - size.width - 2)
        frame = CGRect(origin: CGPoint(x: x, y: key.minY - size.height + 4), size: size)
        layoutIfNeeded()
        isHidden = false
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        transform = CGAffineTransform(translationX: 0, y: 12).scaledBy(x: 0.8, y: 0.8)
        UIView.animate(springDuration: 0.22, bounce: 0.35, options: .allowUserInteraction) {
            self.transform = .identity
        }
    }

    func hide() { isHidden = true }
}
