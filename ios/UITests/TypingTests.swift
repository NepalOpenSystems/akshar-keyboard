import XCTest

final class TypingTests: KeyboardTestCase {
    private func start(_ name: String = "words") throws -> XCUIElement {
        app.launchArguments.append("-fields")
        app.launch()
        let field = open(name)
        try waitForKeyboard()
        return field
    }

    func testLettersTurnIntoNepali() throws {
        let field = try start()
        type("mero naam")
        XCTAssertTrue(app.buttons["नाम"].waitForExistence(timeout: 3))
        picture("typing")
        type(" ")
        expect(field, "मेरो नाम ")
        XCTAssertGreaterThan(app.buttons.count, 3)
        picture("next-words")
        type("ram ho")
        key("।").tap()
        expect(field, "मेरो नाम राम हो।")
    }

    func testPickingWords() throws {
        let field = try start()
        type("ghar")
        XCTAssertTrue(app.buttons["घर"].waitForExistence(timeout: 3))
        app.buttons["घर"].tap()
        expect(field, "घर ")
        type("ok")
        app.buttons["ok"].tap()
        expect(field, "घर ok ")
    }

    func testAMistakeIsPutRight() throws {
        let field = try start()
        type("nepali")
        app.buttons["nepali"].tap()
        type("<<<<<<<")
        expect(field, "")
        UIPasteboard.general.string = "म नेपालि "
        field.press(forDuration: 1.2)
        app.menuItems["Paste"].tap()
        let fix = app.buttons["Correct to नेपाली"]
        XCTAssertTrue(fix.waitForExistence(timeout: 4))
        picture("correction")
        fix.tap()
        expect(field, "म नेपाली ")
    }

    func testDeletingAndEnding() throws {
        let field = try start()
        type("naamm< ghar< ")
        XCTAssertTrue(text(of: field).hasPrefix("नाम "))
        key("Delete").press(forDuration: 5)
        expect(field, "")
        type("ram")
        key("Space").tap()
        key("Space").tap()
        XCTAssertTrue(["राम। ", "राम  "].contains(text(of: field)))
    }

    func testNumbersSignsAndHeldKeys() throws {
        let field = try start()
        type("ram")
        type("#12")
        expect(field, "राम12")
        picture("numbers")
        key("रु").tap()
        type("#")
        picture("signs")
        key("€").tap()
        key("Letters").tap()
        key("q").press(forDuration: 0.8)
        expect(field, "राम12रु€१")
    }

    func testEnglish() throws {
        let field = try start()
        app.buttons["Switch to English"].tap()
        XCTAssertTrue(app.buttons["Switch to Nepali"].waitForExistence(timeout: 2))
        XCTAssertTrue(key("H").waitForExistence(timeout: 2))
        type("H")
        type("ello")
        picture("english")
        type(" you")
        expect(field, "Hello you")
        app.buttons["Switch to Nepali"].tap()
        type(" ghar ")
        expect(field, "Hello you घर ")
        key("Capital letters").doubleTap()
        type("A")
        type("B")
        XCTAssertTrue(text(of: field).hasSuffix("AB"))
        type("^")
    }

    func testMovingTheCursor() throws {
        let field = try start()
        type("ram ghar ")
        expect(field, "राम घर ")
        let space = key("Space")
        let middle = space.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        middle.press(
            forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -60, dy: 0)), withVelocity: .slow,
            thenHoldForDuration: 0)
        type("#1")
        let text = text(of: field)
        XCTAssertEqual(text.count, "राम घर ".count + 1)
        XCTAssertFalse(text.hasSuffix("1"), text)
    }

    func testFieldsThatNeedOtherKeys() throws {
        app.launchArguments.append("-fields")
        app.launch()
        _ = open("words")
        try waitForKeyboard()

        let search = open("search")
        try waitForKeyboard()
        XCTAssertTrue(key("Search").waitForExistence(timeout: 3))
        type("nepal")
        key("Search").tap()
        XCTAssertTrue(text(of: search).hasPrefix("नेपाल"), text(of: search))

        for (name, typed) in [("code", "ram123"), ("email", "ram@ho.np"), ("web", "nepal.np/a")] {
            let field = open(name)
            XCTAssertTrue(app.buttons["Switch to English"].waitForNonExistence(timeout: 3), name)
            for letter in typed {
                if letter.isNumber, !key("1").exists { type("#") }
                if letter.isLetter, !key("q").exists { key("Letters").tap() }
                key(String(letter)).tap()
            }
            expect(field, typed)
            picture("field-\(name)")
            if !key("q").exists { key("Letters").tap() }
        }
        let number = open("number")
        XCTAssertTrue(key("q").waitForNonExistence(timeout: 3))
        type("120<")
        expect(number, "12")
        picture("field-number")
        let decimal = open("decimal")
        XCTAssertTrue(key(".").waitForExistence(timeout: 3))
        type("1.5")
        expect(decimal, "1.5")
        let signs = open("signs")
        XCTAssertTrue(key("(").waitForExistence(timeout: 3))
        type("7(")
        expect(signs, "7(")
        // iOS keeps its own keys for telephone numbers.
        _ = open("phone")
        XCTAssertTrue(app.keys["*"].exists || !key("Space").exists)
        _ = open("words")
        XCTAssertTrue(app.buttons["Switch to English"].waitForExistence(timeout: 5))
        type("ma ")
        expect(open("words"), "म ")
    }

    func testPasswordsAreLeftToThePhone() throws {
        app.launchArguments.append("-password")
        app.launch()
        _ = open("secret")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Switch to English"].exists)
    }

    func testTurningThePhoneInAWord() throws {
        let field = try start()
        type("gha")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(key("r").waitForExistence(timeout: 5))
        type("r")
        picture("sideways")
        type(" ")
        expect(field, "घर ")
        XCUIDevice.shared.orientation = .portrait
    }

    func testAVeryLongWord() throws {
        let field = try start()
        type("kathmandukathmandukathmandukathmandukathmandukathmandukathmandukath")
        type(" ")
        XCTAssertFalse(text(of: field).contains("k"))
        XCTAssertGreaterThan(text(of: field).count, 5)
    }

    func testLeavingAndComingBack() throws {
        let field = try start()
        type("ram")
        XCUIDevice.shared.press(.home)
        app.activate()
        field.tap()
        try waitForKeyboard()
        type(" ")
        expect(field, "राम ")
    }
}
