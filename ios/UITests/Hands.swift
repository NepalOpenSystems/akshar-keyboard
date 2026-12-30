import XCTest

/// Types on the Akshar keyboard with real touches. Akshar has to be turned on.
@MainActor
class KeyboardTestCase: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-AppleLanguages", "(en)"]
    }

    func open(_ name: String) -> XCUIElement {
        let field = app.descendants(matching: .any).matching(identifier: name).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        return field
    }

    /// Goes through the keyboards with the globe until Akshar is there, as a person would.
    func waitForKeyboard() throws {
        for _ in 0..<4 {
            if app.buttons["Switch to English"].waitForExistence(timeout: 6) { return }
            let globe = app.buttons["Next keyboard"]
            if globe.exists { globe.tap() }
        }
        throw XCTSkip("Turn on Akshar first.")
    }

    func type(_ text: String) {
        for letter in text {
            switch letter {
            case " ": key("Space").tap()
            case "<": key("Delete").tap()
            case "\n": key("New line").tap()
            case "^": key("Capital letters").tap()
            case "#": key("Numbers and signs").tap()
            default: key(String(letter)).tap()
            }
        }
    }

    func key(_ name: String) -> XCUIElement { app.keys[name].firstMatch }

    func text(of field: XCUIElement) -> String { field.value as? String ?? "" }

    func expect(_ field: XCUIElement, _ wanted: String, line: UInt = #line) {
        let isRight = XCTNSPredicateExpectation(
            predicate: NSPredicate { [weak self] _, _ in
                MainActor.assumeIsolated { self?.text(of: field) == wanted }
            }, object: nil)
        if XCTWaiter().wait(for: [isRight], timeout: 4) != .completed {
            XCTFail("“\(text(of: field))” should be “\(wanted)”", line: line)
        }
    }

    /// Keeps a picture in the test report, and in the folder that `TEST_RUNNER_AKSHAR_PICTURES` names.
    func picture(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["AKSHAR_PICTURES"] {
            try? shot.pngRepresentation.write(to: URL(filePath: folder).appending(path: "\(name).png"))
        }
    }
}
