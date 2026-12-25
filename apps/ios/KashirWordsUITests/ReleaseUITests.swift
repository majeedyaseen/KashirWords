import XCTest

/// Release checks that need the running app (iOS M7).
@MainActor
final class ReleaseUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }
    override func tearDown() async throws { XCUIDevice.shared.orientation = .portrait }

    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    private func launch(_ page: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KWGallery", page] + extra
        app.launch()
        return app
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.isHittable, element.description)
    }

    /// Master plan §9: nothing a child taps leads out of the app.
    func testLinksOutOfTheAppNeedAGrownUp() throws {
        for size in [[], Self.largest] {
            let app = launch("profile", size)
            let door = app.buttons["For grown-ups"]
            XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
            reveal(door, in: app)
            app.swipeUp()
            for link in ["Email", "LinkedIn", "Twitter"] { XCTAssertFalse(app.buttons[link].exists, link) }
            reveal(door, in: app)
            door.tap()
            let contact = app.buttons["Contact us"]
            XCTAssertTrue(app.staticTexts["For grown-ups"].waitForExistence(timeout: 5))
            keep("grown-ups-\(size.count)")
            reveal(contact, in: app)
            XCTAssertFalse(app.buttons["Email"].exists)
            contact.tap()

            let question = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '×'")).firstMatch
            XCTAssertTrue(question.waitForExistence(timeout: 5))
            let numbers = question.label.split { !$0.isNumber }.compactMap { Int($0) }
            let field = app.textFields["Answer"], open = app.buttons["Open"]
            field.tap()
            field.typeText("1")
            open.tap()
            XCTAssertTrue(app.staticTexts["That is not the answer yet."].waitForExistence(timeout: 3))
            XCTAssertFalse(app.buttons["Email"].exists)
            keep("gate-\(size.count)")
            field.typeText(XCUIKeyboardKey.delete.rawValue + "\(numbers[0] * numbers[1])")
            open.tap()
            reveal(app.buttons["Email"], in: app)
            keep("links-\(size.count)")
        }
    }

    func testLeavingALessonAsksFirstAtAnyTextSize() throws {
        for size in [[], Self.largest] {
            let app = launch("exercise-pictureRecognition", size)
            let leave = app.buttons["Leave lesson"]
            XCTAssertTrue(leave.waitForExistence(timeout: 10))
            leave.tap()
            let stay = app.buttons["Keep playing"]
            XCTAssertTrue(stay.waitForExistence(timeout: 3))
            for button in [stay, app.buttons["Leave"]] {
                XCTAssertTrue(app.frame.contains(button.frame), "\(button) leaves the screen")
                XCTAssertTrue(button.isHittable)
            }
            keep("leave-\(size.count)")
            try app.performAccessibilityAudit(for: .textClipped)
            stay.tap()
            XCTAssertTrue(stay.waitForNonExistence(timeout: 3))
            XCTAssertTrue(app.buttons["choice-1"].isHittable)
        }
    }

    func testFailuresExplainThemselvesAtAnyTextSize() {
        for size in [[], Self.largest] {
            var app = launch("failed", size)
            XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 10))
            reveal(app.buttons["Try again"], in: app)
            keep("failed-\(size.count)")
            app = launch("home-error", size)
            let ok = app.alerts.buttons["OK"]
            XCTAssertTrue(ok.waitForExistence(timeout: 10))
            keep("error-\(size.count)")
            ok.tap()
            XCTAssertTrue(ok.waitForNonExistence(timeout: 3))
        }
    }

    func testGrownUpsPageAndWelcomePassTheAccessibilityAudit() throws {
        for page in ["grown-ups", "welcome"] {
            let app = launch(page)
            sleep(2)
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .contrast, .textClipped]) { issue in
                guard issue.auditType == .contrast, let element = issue.element else { return false }
                // Disabled buttons are exempt (WCAG 1.4.3). Text cut by the bottom edge can't be sampled.
                return !element.isEnabled || (page == "grown-ups" && element.frame.maxY > app.frame.maxY - 60)
            }
        }
    }

    /// An iPad can be turned; the iPhone app is portrait only.
    func testScreensWorkOnATurnedIPad() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad only") }
        XCUIDevice.shared.orientation = .landscapeLeft
        for (page, button) in [("welcome", "Start learning"), ("home", "signpost"), ("exercise-pictureRecognition", "choice-1"),
                               ("exercise-memoryMatching", "card-1"), ("exercise-dragDropMatching", "token-1"), ("celebration", nil), ("profile", "Done")] {
            let app = launch(page)
            sleep(3)
            XCTAssertGreaterThan(app.frame.width, app.frame.height, page)
            keep("landscape-\(page)")
            if let button {
                XCTAssertTrue(app.buttons[button].exists, page)
                XCTAssertTrue(app.frame.contains(app.buttons[button].frame), "\(page): \(button) leaves the screen")
            }
        }
    }
}
