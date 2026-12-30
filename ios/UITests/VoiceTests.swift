import AVFoundation
import XCTest

/// Speaks with recordings, which `TEST_RUNNER_AKSHAR_RECORDINGS` names, in place of the microphone.
final class VoiceTests: KeyboardTestCase {
    private func start(_ recording: String?) throws -> XCUIElement {
        if let recording {
            guard let folder = ProcessInfo.processInfo.environment["AKSHAR_RECORDINGS"] else {
                throw XCTSkip("There are no recordings.")
            }
            app.launchEnvironment["AKSHAR_SOUND"] = "\(folder)/\(recording)"
        }
        app.launch()
        let editor = app.descendants(matching: .any).matching(identifier: "editor").firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        picture("home")
        app.buttons["Voice typing"].tap()
        return editor
    }

    func testSpeechTurnsIntoNepaliAndReachesTheKeyboard() throws {
        let editor = try start("test_slr54_03.wav")
        XCTAssertTrue(app.staticTexts["धर्मशाला पनि बनाउन"].waitForExistence(timeout: 15))
        picture("speaking")
        XCTAssertTrue(app.buttons["Finish"].waitForNonExistence(timeout: 10))
        expect(editor, "धर्मशाला पनि बनाउन")
        picture("spoken")
        app.buttons["Copy"].tap()
        XCTAssertTrue(app.buttons["Copied"].waitForExistence(timeout: 1))
        app.buttons["Clear"].tap()
        editor.tap()
        try waitForKeyboard()
        let chip = app.buttons["What you said: धर्मशाला पनि बनाउन"]
        XCTAssertTrue(chip.waitForExistence(timeout: 4))
        picture("spoken-in-keyboard")
        chip.tap()
        expect(editor, "धर्मशाला पनि बनाउन")
        XCTAssertFalse(chip.exists)
    }

    func testFinishingEarlyKeepsTheWordsAndCancelDropsThem() throws {
        let editor = try start("test_fleurs_01.wav")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'सबै'")).firstMatch.waitForExistence(
                timeout: 15))
        app.buttons["Finish"].tap()
        XCTAssertTrue(app.buttons["Finish"].waitForNonExistence(timeout: 5))
        let words = text(of: editor)
        XCTAssertTrue(words.contains("सबै"), words)

        app.buttons["Voice typing"].tap()
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'कार्य'")).element(boundBy: 0).waitForExistence(
                timeout: 15))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Finish"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(text(of: editor), words)
    }

    func testLeavingTheAppStopsListening() throws {
        let editor = try start("test_fleurs_01.wav")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'कार्य'")).firstMatch.waitForExistence(
                timeout: 15))
        XCUIDevice.shared.press(.home)
        _ = app.wait(for: .runningBackground, timeout: 5)
        app.activate()
        XCTAssertTrue(app.buttons["Finish"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(text(of: editor).contains("कार्य"))
    }

    func testTurningThePhoneWhileSpeakingKeepsTheWords() throws {
        let editor = try start("test_slr54_03.wav")
        XCTAssertTrue(app.buttons["Finish"].waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["Finish"].waitForNonExistence(timeout: 15))
        XCUIDevice.shared.orientation = .portrait
        expect(editor, "धर्मशाला पनि बनाउन")
    }

    func testSilenceCanBeTriedAgain() throws {
        let sound = FileManager.default.temporaryDirectory.appending(path: "silence.wav")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let quiet = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_600))
        quiet.frameLength = 1_600
        try AVAudioFile(forWriting: sound, settings: format.settings).write(from: quiet)
        app.launchEnvironment["AKSHAR_SOUND"] = sound.path()
        let editor = try start(nil)
        let again = app.buttons["Speak again"]
        XCTAssertTrue(again.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Nothing was heard. Tap to try again."].exists)
        picture("silence")
        again.tap()
        XCTAssertTrue(app.buttons["Finish"].waitForExistence(timeout: 3))
        XCTAssertTrue(again.waitForExistence(timeout: 20))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(again.waitForNonExistence(timeout: 3))
        expect(editor, "")
    }

    func testRefusedMicrophone() throws {
        app.resetAuthorizationStatus(for: .microphone)
        _ = try start(nil)
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 8))
        alert.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Allow the microphone"].waitForExistence(timeout: 5))
        picture("microphone-refused")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Allow the microphone"].waitForNonExistence(timeout: 5))
    }
}
