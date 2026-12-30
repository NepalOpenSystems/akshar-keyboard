import UIKit

/// The language switch and the suggestions, above the keys.
final class Bar: UIView {
    var onLanguage: () -> Void = {}
    var onPick: (Suggestion) -> Void = { _ in }

    private let language = LanguageSwitch()
    private let scroll = UIScrollView()
    private let row = UIStackView()
    private var shown: [Suggestion] = []

    /// Three suggestions fit. The rest are a swipe away.
    private static let visible: CGFloat = 3

    override init(frame: CGRect) {
        super.init(frame: frame)
        language.addAction(UIAction { [weak self] _ in self?.onLanguage() }, for: .touchUpInside)
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = false
        // The system would blur the words near the edges, as it does under a title.
        for edge in [scroll.topEdgeEffect, scroll.bottomEdgeEffect, scroll.leftEdgeEffect, scroll.rightEdgeEffect] {
            edge.isHidden = true
        }
        row.alignment = .fill
        for view in [language, scroll, row] { view.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(language)
        addSubview(scroll)
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            language.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            language.centerYAnchor.constraint(equalTo: centerYAnchor),
            language.widthAnchor.constraint(equalToConstant: 72),
            language.heightAnchor.constraint(equalToConstant: 34),
            scroll.leadingAnchor.constraint(equalTo: language.trailingAnchor, constant: 4),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ language: Typist.Language, isOffered: Bool, animated: Bool) {
        self.language.show(language, animated: animated)
        self.language.isHidden = !isOffered
    }

    func show(_ suggestions: [Suggestion]) {
        guard suggestions != shown else { return }
        shown = suggestions
        for button in row.arrangedSubviews { button.removeFromSuperview() }
        for (index, suggestion) in suggestions.enumerated() {
            let button = Self.button(suggestion)
            button.addAction(UIAction { [weak self] _ in self?.onPick(suggestion) }, for: .touchUpInside)
            if index > 0 { addLine(to: button) }
            row.addArrangedSubview(button)
            let share = button.widthAnchor.constraint(
                greaterThanOrEqualTo: scroll.frameLayoutGuide.widthAnchor, multiplier: 1 / Self.visible)
            let most = button.widthAnchor.constraint(
                lessThanOrEqualTo: scroll.frameLayoutGuide.widthAnchor, multiplier: suggestions.count > 1 ? 0.66 : 1)
            NSLayoutConstraint.activate([share, most])
        }
        scroll.contentOffset = .zero
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.12
        row.layer.add(fade, forKey: "fade")
    }

    private func addLine(to button: UIButton) {
        let line = UIView()
        line.backgroundColor = Palette.line
        line.isUserInteractionEnabled = false
        line.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            line.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            line.widthAnchor.constraint(equalToConstant: 1),
            line.heightAnchor.constraint(equalToConstant: 20),
        ])
    }

    private static func button(_ suggestion: Suggestion) -> UIButton {
        var look = UIButton.Configuration.plain()
        var words = AttributedString(suggestion.text)
        var weight = UIFont.Weight.regular
        look.baseForegroundColor = Palette.text
        look.image = nil
        var label = suggestion.text
        switch suggestion.kind {
        case .next: weight = .semibold
        case .typed: look.baseForegroundColor = Palette.faint
        case .fix:
            look.image = UIImage(systemName: "wand.and.sparkles")
            look.baseForegroundColor = Palette.accent
            label = String(localized: "Correct to \(suggestion.text)")
        case .spoken:
            look.image = UIImage(systemName: "mic.fill")
            look.baseForegroundColor = Palette.accent
            label = String(localized: "What you said: \(suggestion.text)")
        case .word: break
        }
        words.font = UIFont.systemFont(ofSize: 18, weight: weight)
        look.attributedTitle = words
        look.imagePadding = 5
        look.preferredSymbolConfigurationForImage = .init(pointSize: 14)
        look.titleLineBreakMode = .byTruncatingTail
        look.contentInsets = .init(top: 0, leading: 8, bottom: 0, trailing: 8)
        let button = UIButton(configuration: look)
        button.configurationUpdateHandler = { button in
            button.alpha = button.isHighlighted ? 0.4 : 1
        }
        button.accessibilityLabel = label
        return button
    }
}

/// अ on one side and A on the other, with a knob that slides between them.
private final class LanguageSwitch: UIControl {
    private let knob = UIView()
    private let nepali = LanguageSwitch.letter("अ")
    private let english = LanguageSwitch.letter("A")
    private var language = Typist.Language.nepali

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Palette.special
        layer.cornerCurve = .continuous
        knob.backgroundColor = Palette.accent
        knob.isUserInteractionEnabled = false
        for view in [knob, nepali, english] { addSubview(view) }
        isAccessibilityElement = true
        accessibilityTraits = .button
        show(.nepali, animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    private static func letter(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 17, weight: .semibold)
        return label
    }

    func show(_ language: Typist.Language, animated: Bool) {
        self.language = language
        let isNepali = language == .nepali
        nepali.textColor = isNepali ? Palette.onAccent : Palette.faint
        english.textColor = isNepali ? Palette.faint : Palette.onAccent
        accessibilityLabel = isNepali ? String(localized: "Switch to English") : String(localized: "Switch to Nepali")
        guard animated, !UIAccessibility.isReduceMotionEnabled else { return place() }
        UIView.animate(springDuration: 0.32, bounce: 0.28, options: .allowUserInteraction) { self.place() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        place()
    }

    private func place() {
        let half = CGRect(x: 0, y: 0, width: bounds.width / 2, height: bounds.height)
        nepali.frame = half
        english.frame = half.offsetBy(dx: half.width, dy: 0)
        knob.frame = (language == .nepali ? nepali : english).frame.insetBy(dx: 3, dy: 3)
        knob.layer.cornerRadius = knob.bounds.height / 2
    }
}
