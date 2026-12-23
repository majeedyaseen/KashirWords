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

    func testMarkerOpensItsCardAndLockedLessonsExplainThemselves() {
        let app = launch("home")
        let current = app.buttons["My family, in progress"]
        XCTAssertTrue(current.waitForExistence(timeout: 10))
        current.tap()
        let play = app.buttons["play-lesson"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertEqual(play.label, "Continue")
        keep("card-in-progress")
        play.tap()
        XCTAssertTrue(app.buttons["Leave lesson"].waitForExistence(timeout: 5))
        keep("lesson")
    }

    func testLockedLessonExplainsHowToOpenIt() {
        let app = launch("home")
        let locked = app.buttons["More family, locked"]
        XCTAssertTrue(locked.waitForExistence(timeout: 10))
        locked.tap()
        XCTAssertTrue(app.staticTexts["Finish “My family” to open this one."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["play-lesson"].exists)
        keep("card-locked")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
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
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .contrast])
    }

    func testHomeWorksAtTheLargestTextSize() {
        let app = launch("home", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["signpost"].waitForExistence(timeout: 10))
        keep("large-text-home")
        let marker = app.buttons["My family, in progress"]
        XCTAssertTrue(marker.waitForExistence(timeout: 5))
        marker.tap()
        XCTAssertTrue(app.buttons["play-lesson"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["play-lesson"].isHittable)
        keep("large-text-card")
    }
}
