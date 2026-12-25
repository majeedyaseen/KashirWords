import XCTest

/// The home map, on demo progress that is held in memory (Debug design gallery).
@MainActor
final class JourneyUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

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

    func testALessonRowStartsTheLesson() {
        let app = launch("home")
        let current = app.buttons["My family, in progress"]
        XCTAssertTrue(current.waitForExistence(timeout: 10))
        keep("home")
        current.tap()
        XCTAssertTrue(app.buttons["Leave lesson"].waitForExistence(timeout: 5))
        keep("lesson")
    }

    func testLockedLessonExplainsHowToOpenIt() {
        let app = launch("home")
        let locked = app.buttons["More family, locked"]
        XCTAssertTrue(locked.waitForExistence(timeout: 10))
        locked.tap()
        XCTAssertTrue(app.staticTexts["Finish “My family” to open this one."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Leave lesson"].exists)
        keep("locked")
        locked.tap()
        XCTAssertTrue(app.staticTexts["Finish “My family” to open this one."].waitForNonExistence(timeout: 5))
    }

    func testFinishingALocationOpensTheNextOne() {
        let app = launch("home-finish")
        let signpost = app.buttons["signpost"]
        XCTAssertTrue(signpost.waitForExistence(timeout: 10))
        signpost.tap()
        let leave = app.buttons["Leave lesson"]
        XCTAssertTrue(leave.waitForExistence(timeout: 5))
        leave.tap()
        app.buttons["Leave"].tap()
        XCTAssertTrue(app.buttons["My family, perfect, all 3 stars"].waitForExistence(timeout: 5))
        keep("reveal")
        let opened = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'ready to play'")).firstMatch
        XCTAssertFalse(opened.exists, "the next location opens only once the map has travelled there")
        XCTAssertTrue(opened.waitForExistence(timeout: 15))
        keep("next-location")
    }

    func testHomePassesTheAccessibilityAudit() throws {
        let app = launch("home")
        XCTAssertTrue(app.buttons["signpost"].waitForExistence(timeout: 10))
        let signpost = app.buttons["signpost"].frame
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .contrast]) { issue in
            // Text that has scrolled under the status bar or the signpost is covered, so its colours
            // can't be sampled. The ratios are checked in VisualWorldTests.
            guard issue.auditType == .contrast, let element = issue.element, element.label != app.buttons["signpost"].label else { return false }
            return element.frame.minY < 62 || element.frame.intersects(signpost)
        }
    }

    func testWelcomeNeedsAChoiceAtAnyTextSize() {
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = XCUIApplication()
            app.launchArguments = ["-KWGallery", "welcome", "-UIPreferredContentSizeCategoryName", size]
            app.launch()
            let start = app.buttons["Start learning"]
            XCTAssertTrue(start.waitForExistence(timeout: 10))
            XCTAssertFalse(start.isEnabled)
            let pictures = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pictures'")).firstMatch
            if !pictures.isHittable { app.swipeUp() }
            pictures.tap()
            XCTAssertTrue(start.isEnabled)
            XCTAssertTrue(start.isHittable)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "welcome-\(size.suffix(4))"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    func testHomeWorksAtTheLargestTextSize() {
        let app = launch("home", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["signpost"].waitForExistence(timeout: 10))
        keep("large-text-home")
        let marker = app.buttons["My family, in progress"]
        XCTAssertTrue(marker.waitForExistence(timeout: 5))
        XCTAssertTrue(marker.isHittable)
        XCTAssertTrue(app.buttons["signpost"].isHittable)
    }
}
