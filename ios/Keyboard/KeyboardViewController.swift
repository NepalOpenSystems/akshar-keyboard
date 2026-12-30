import UIKit
import os

final class KeyboardViewController: UIInputViewController {
    private let log = Logger(subsystem: "org.nepalopensystems.akshar.fit", category: "measure")
    private var configuration = Configuration.all[0]
    private lazy var engine = Engine(configuration: configuration)
    private let keys = KeyboardView()
    private var conversion: Task<Void, Never>?
    /// The word the guesses on screen belong to.
    private var converted: (word: String, guesses: [String])?

    override func viewDidLoad() {
        super.viewDidLoad()
        let saved = UserDefaults.standard.integer(forKey: "configuration")
        if Configuration.all.indices.contains(saved) { configuration = Configuration.all[saved] }

        keys.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keys)
        NSLayoutConstraint.activate([
            keys.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keys.topAnchor.constraint(equalTo: view.topAnchor),
            keys.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            keys.heightAnchor.constraint(equalToConstant: 276),
        ])
        keys.configurationName = configuration.name
        keys.onKey = { [weak self] in self?.press($0) }
        keys.nextKeyboard.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        keys.nextKeyboard.isHidden = !needsInputModeSwitchKey
    }

    override func textDidChange(_ textInput: (any UITextInput)?) {
        super.textDidChange(textInput)
        if currentWord.isEmpty { clear() }
    }

    /// The Latin letters just before the cursor.
    private var currentWord: String {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        return String(before.reversed().prefix { $0.isASCII && $0.isLetter }.reversed())
    }

    private func press(_ key: KeyboardView.Key) {
        switch key {
        case .letter(let letter):
            textDocumentProxy.insertText(letter)
            convert()
        case .delete:
            textDocumentProxy.deleteBackward()
            convert()
        case .space:
            if let guess = guessesForCurrentWord.first { replaceWord(with: guess) }
            textDocumentProxy.insertText(" ")
            clear()
        case .guess(let guess):
            replaceWord(with: guess)
            clear()
        case .configuration:
            nextConfiguration()
        case .measure:
            measure()
        }
    }

    private var guessesForCurrentWord: [String] {
        guard let converted, converted.word == currentWord else { return [] }
        return converted.guesses
    }

    private func replaceWord(with guess: String) {
        for _ in currentWord { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(guess)
    }

    private func clear() {
        conversion?.cancel()
        converted = nil
        keys.guesses = []
    }

    private func convert() {
        let word = currentWord
        guard !word.isEmpty else { return clear() }
        conversion?.cancel()
        conversion = Task { [weak self, engine] in
            do {
                guard let guesses = try await engine.guesses(for: word.lowercased()), !Task.isCancelled else { return }
                self?.converted = (word, guesses)
                self?.keys.guesses = guesses
            } catch {
                self?.keys.show(report: "\(error)")
            }
        }
    }

    private func nextConfiguration() {
        let index = (Configuration.all.firstIndex(of: configuration) ?? 0) + 1
        configuration = Configuration.all[index % Configuration.all.count]
        UserDefaults.standard.set(index % Configuration.all.count, forKey: "configuration")
        keys.configurationName = configuration.name
        clear()
        Task { [engine, configuration] in await engine.use(configuration) }
    }

    private func measure() {
        clear()
        keys.show(report: String(localized: "Measuring…"), canClose: false)
        Task { [weak self, engine] in
            do {
                let report = try await engine.measure()
                self?.log.notice("\(report.json, privacy: .public)")
                self?.keys.show(report: report.text)
            } catch {
                self?.log.error("\(String(describing: error), privacy: .public)")
                self?.keys.show(report: "\(error)")
            }
        }
    }
}
