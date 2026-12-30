import UIKit

final class KeyboardViewController: UIInputViewController {
    private static let languageKey = "language"
    private static let spokenKey = "spoken"

    private let bar = Bar()
    private let keys = KeysView()
    private lazy var typist = Typist(
        paper: self, thinker: Thinker(resources: Bundle.main.bundleURL, caches: .cachesDirectory))
    private var barHeight: NSLayoutConstraint?
    private var keysHeight: NSLayoutConstraint?
    private var shift = Shift.off
    private var lastShift: ContinuousClock.Instant?
    /// Signs that addresses need next to the space bar.
    private var address: String?

    override func loadView() {
        let view = ClickingView(frame: .zero, inputViewStyle: .keyboard)
        view.allowsSelfSizing = true
        inputView = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let saved = UserDefaults.standard.string(forKey: Self.languageKey)
        typist.language = saved.flatMap(Typist.Language.init) ?? .nepali

        for part in [bar, keys] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        let barHeight = bar.heightAnchor.constraint(equalToConstant: 46)
        let keysHeight = keys.heightAnchor.constraint(equalToConstant: 216)
        // The system sizes the view first, and only then asks us.
        keysHeight.priority = .init(999)
        self.barHeight = barHeight
        self.keysHeight = keysHeight
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            keys.topAnchor.constraint(equalTo: bar.bottomAnchor),
            keys.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keys.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4),
            barHeight, keysHeight,
        ])

        typist.onSuggestions = { [weak self] in self?.bar.show($0) }
        typist.onSpokenUsed = { UserDefaults.standard.set($0, forKey: Self.spokenKey) }
        bar.onPick = { [weak self] in
            self?.typist.pick($0)
            self?.settleShift()
        }
        bar.onLanguage = { [weak self] in self?.switchLanguage() }
        keys.onKey = { [weak self] in self?.press($0) }
        keys.onDeleteWord = { [weak self] in self?.typist.deleteWord() }
        keys.onMoveCursor = { [weak self] in self?.moveCursor($0) }
        keys.onPress = { UIDevice.current.playInputClick() }
        keys.globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        registerForTraitChanges([UITraitVerticalSizeClass.self]) { (self: Self, _) in self.size() }
        size()
        typist.warmUp()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        typist.doubleSpaceEndsSentence = Shared.doubleSpaceEndsSentence
        let used = UserDefaults.standard.string(forKey: Self.spokenKey)
        typist.spoken = Shared.spoken().flatMap { $0.id == used ? nil : $0 }
        readField(isNew: true)
    }

    override func textDidChange(_ textInput: (any UITextInput)?) {
        super.textDidChange(textInput)
        readField(isNew: false)
    }

    override func selectionDidChange(_ textInput: (any UITextInput)?) {
        super.selectionDidChange(textInput)
        typist.refresh()
    }

    /// Another app, or the next field, may want other keys.
    private func readField(isNew: Bool) {
        let field = textDocumentProxy
        let type = field.keyboardType ?? .default
        let secrets: Set<UITextContentType> = [.username, .password, .newPassword, .oneTimeCode, .emailAddress, .URL]
        let isSecret = (field.textContentType ?? nil).map(secrets.contains) ?? false
        let digits: Page? =
            switch type {
            case .numberPad, .asciiCapableNumberPad, .phonePad: .pad(point: false)
            case .decimalPad: .pad(point: true)
            default: nil
            }
        address =
            switch type {
            case .emailAddress: "@."
            case .URL: "/."
            default: nil
            }
        let isExact = digits != nil || address != nil || isSecret || type == .asciiCapable
        let kind: Typist.Field = isExact ? .exact : .words
        let isOther = isNew || kind != typist.kind
        typist.kind = kind
        overrideUserInterfaceStyle = field.keyboardAppearance == .dark ? .dark : .unspecified

        if let digits {
            show(digits)
        } else if isOther {
            show(type == .numbersAndPunctuation ? .numbers : .letters)
        } else if case .pad = keys.page {
            show(.letters)
        } else {
            show(keys.page)
        }
        bar.show(typist.language, isOffered: !isExact, animated: false)
        typist.refresh()
        settleShift()
    }

    private func show(_ page: Page) {
        let isNepali = typist.language == .nepali && typist.kind == .words
        keys.show(page, .init(globe: needsInputModeSwitchKey, address: address, isNepali: isNepali))
        dress()
    }

    private func dress() {
        let isNepali = typist.language == .nepali && typist.kind == .words
        keys.style = .init(
            shift: shift, space: isNepali ? "नेपाली" : "English", enter: textDocumentProxy.returnKeyType ?? .default)
    }

    private func press(_ key: Key) {
        switch key {
        case .sign(let sign, _):
            let isLetter = sign.unicodeScalars.allSatisfy(\.isEnglishLetter)
            typist.type(isLetter && shift != .off ? sign.uppercased() : sign)
            if sign == "'", keys.page != .letters { show(.letters) }
        case .space:
            typist.space()
            if keys.page == .numbers || keys.page == .signs { show(.letters) }
        case .enter:
            typist.enter()
        case .delete:
            typist.delete()
        case .shift:
            pressShift()
            return
        case .page(let page):
            show(page)
            return
        case .globe:
            advanceToNextInputMode()
            return
        }
        settleShift()
    }

    /// Twice quickly keeps the capitals on.
    private func pressShift() {
        let now = ContinuousClock.now
        let isSecond = lastShift.map { now - $0 < .milliseconds(320) } ?? false
        shift = isSecond ? .locked : shift == .off ? .once : .off
        lastShift = now
        dress()
    }

    /// Capitals start English sentences. Nepali has none.
    private func settleShift() {
        guard shift != .locked else { return dress() }
        let wants = textDocumentProxy.autocapitalizationType ?? .sentences
        let isEnglish = typist.language == .english && typist.kind == .words
        shift = isEnglish && (wants == .allCharacters || wants != .none && typist.startsSentence) ? .once : .off
        dress()
    }

    private func switchLanguage() {
        typist.settle()
        typist.language = typist.language.other
        UserDefaults.standard.set(typist.language.rawValue, forKey: Self.languageKey)
        shift = .off
        bar.show(typist.language, isOffered: true, animated: true)
        show(keys.page)
        settleShift()
    }

    private func moveCursor(_ steps: Int) {
        textDocumentProxy.adjustTextPosition(byCharacterOffset: steps)
        typist.refresh()
    }

    /// Sideways there is less room, so everything is lower.
    private func size() {
        let isLow = traitCollection.verticalSizeClass == .compact
        barHeight?.constant = isLow ? 38 : 46
        keysHeight?.constant = isLow ? 156 : 216
    }
}

extension KeyboardViewController: Paper {
    var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }
    var hasSelection: Bool { textDocumentProxy.selectedText?.isEmpty == false }
    func insert(_ text: String) { textDocumentProxy.insertText(text) }
    func deleteBackward() { textDocumentProxy.deleteBackward() }
}

/// Lets the keys click, if the phone's settings say so.
private final class ClickingView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}
