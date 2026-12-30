import UIKit

/// Guesses on top, QWERTY below, and the measurements over the keys when asked for.
final class KeyboardView: UIView {
    enum Key {
        case letter(String)
        case delete, space, configuration, measure
        case guess(String)
    }

    var onKey: (Key) -> Void = { _ in }
    let nextKeyboard = KeyboardView.button(image: "globe")

    var guesses: [String] = [] {
        didSet {
            for (index, button) in guessButtons.enumerated() {
                let guess = index < guesses.count ? guesses[index] : ""
                button.configuration?.title = guess
                button.isEnabled = !guess.isEmpty
            }
        }
    }

    var configurationName = "" {
        didSet { configurationKey.configuration?.title = configurationName }
    }

    private var guessButtons: [UIButton] = []
    private let configurationKey = KeyboardView.button(title: "")
    private let report = UITextView()
    private let close = KeyboardView.button(image: "xmark")

    override init(frame: CGRect) {
        super.init(frame: frame)

        guessButtons = (0..<4).map { index in
            let button = Self.button(title: "")
            button.isEnabled = false
            button.addAction(
                UIAction { [weak self] _ in
                    guard let self, index < guesses.count else { return }
                    onKey(.guess(guesses[index]))
                }, for: .touchUpInside)
            return button
        }

        let top = Self.row(["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"].map(letterKey))
        let middle = Self.row(["a", "s", "d", "f", "g", "h", "j", "k", "l"].map(letterKey))
        let delete = key(Self.button(image: "delete.left"), .delete)
        let bottom = Self.row(["z", "x", "c", "v", "b", "n", "m"].map(letterKey) + [delete])

        let measure = key(Self.button(title: String(localized: "Measure")), .measure)
        let space = key(Self.button(title: String(localized: "space")), .space)
        _ = key(configurationKey, .configuration)
        let last = UIStackView(arrangedSubviews: [nextKeyboard, configurationKey, space, measure])
        last.spacing = 4
        for button in [nextKeyboard, configurationKey, measure] {
            button.widthAnchor.constraint(equalTo: last.widthAnchor, multiplier: button == nextKeyboard ? 0.11 : 0.22)
                .isActive = true
        }

        let rows = UIStackView(arrangedSubviews: [Self.row(guessButtons), top, middle, bottom, last])
        rows.axis = .vertical
        rows.distribution = .fillEqually
        rows.spacing = 7

        report.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        report.isEditable = false
        report.isSelectable = false
        report.topEdgeEffect.isHidden = true
        report.backgroundColor = .systemBackground
        report.isHidden = true
        close.isHidden = true
        close.addAction(
            UIAction { [weak self] _ in
                self?.report.isHidden = true
                self?.close.isHidden = true
            }, for: .touchUpInside)

        for view in [rows, report, close] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            rows.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            rows.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            rows.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            report.leadingAnchor.constraint(equalTo: leadingAnchor),
            report.trailingAnchor.constraint(equalTo: trailingAnchor),
            report.topAnchor.constraint(equalTo: topAnchor),
            report.bottomAnchor.constraint(equalTo: bottomAnchor),
            close.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            close.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            close.widthAnchor.constraint(equalToConstant: 40),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    func show(report text: String, canClose: Bool = true) {
        report.text = text
        report.isHidden = false
        close.isHidden = !canClose
    }

    private func letterKey(_ letter: String) -> UIButton {
        key(Self.button(title: letter), .letter(letter))
    }

    private func key(_ button: UIButton, _ key: Key) -> UIButton {
        button.addAction(UIAction { [weak self] _ in self?.onKey(key) }, for: .touchUpInside)
        return button
    }

    private static func row(_ buttons: [UIButton]) -> UIStackView {
        let row = UIStackView(arrangedSubviews: buttons)
        row.distribution = .fillEqually
        row.spacing = 4
        return row
    }

    private static func button(title: String? = nil, image: String? = nil) -> UIButton {
        var configuration = UIButton.Configuration.gray()
        configuration.title = title
        configuration.image = image.flatMap { UIImage(systemName: $0) }
        configuration.contentInsets = .zero
        configuration.baseForegroundColor = .label
        configuration.titleLineBreakMode = .byTruncatingTail
        let button = UIButton(configuration: configuration)
        button.accessibilityIdentifier = title ?? image
        return button
    }
}
