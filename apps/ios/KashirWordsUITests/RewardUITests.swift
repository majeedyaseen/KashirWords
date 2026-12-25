import XCTest

/// The celebration, badges and settings, on demo progress held in memory (Debug design gallery).
@MainActor
final class RewardUITests: XCTestCase {
    private let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    override func setUp() async throws { continueAfterFailure = false }

    private func launch(_ page: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KWGallery", page] + extra
        app.launch()
        return app
    }

    private func points(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'experience points'")).firstMatch
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testCelebrationWalksThroughEverythingEarned() {
        let app = launch("celebration")
        XCTAssertTrue(app.staticTexts["You did it"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Today’s goal reached!, 40 of 40 XP"].waitForExistence(timeout: 12))
        XCTAssertTrue(points(app).exists)
        XCTAssertEqual(points(app).label, "50 experience points earned")
        keep("summary")
        app.buttons["celebration-continue"].tap()
        XCTAssertTrue(app.staticTexts["A new badge"].waitForExistence(timeout: 5))
        sleep(2)
        keep("badge")
        app.buttons["celebration-continue"].tap()
        XCTAssertTrue(app.staticTexts["A new place is open"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Next: Count to ten"].isHittable)
        XCTAssertTrue(app.buttons["Back to the path"].isHittable)
        sleep(3)
        keep("place")
    }

    func testCelebrationNeverHoldsTheLearnerBack() {
        let app = launch("celebration")
        let go = app.buttons["celebration-continue"]
        XCTAssertTrue(go.waitForExistence(timeout: 10))
        go.tap()
        go.tap()
        XCTAssertTrue(app.staticTexts["A new place is open"].waitForExistence(timeout: 5))
    }

    func testAReplayIsPraisedWithoutPoints() {
        let app = launch("celebration-replay")
        XCTAssertTrue(app.staticTexts["Practice keeps words fresh"].waitForExistence(timeout: 10))
        XCTAssertFalse(points(app).exists)
        keep("replay")
    }

    func testRewardsWorkAtTheLargestTextSize() {
        for (page, title) in [("celebration", "You did it"), ("celebration-badges", "A new badge"), ("celebration-place", "A new place is open")] {
            let app = launch(page, large)
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10))
            sleep(4)
            keep("large-\(page)")
            let button = app.buttons[page == "celebration-place" ? "Next: Count to ten" : "celebration-continue"]
            XCTAssertTrue(button.isHittable, page)
        }
    }

    func testRewardsPassTheAccessibilityAudit() throws {
        for page in ["celebration", "celebration-badges", "celebration-place"] {
            let app = launch(page)
            XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 10))
            sleep(6)
            // Text scrolled partly under the buttons fades out there, so its contrast is judged once
            // it is clear of them: the summary is audited again after scrolling to its end.
            for pass in 0..<(page == "celebration" ? 2 : 1) {
                if pass == 1 { app.swipeUp(); sleep(1) }
                let fade = app.buttons.matching(NSPredicate(format: "identifier == 'celebration-continue' OR label BEGINSWITH 'Next: '")).firstMatch.frame.minY - 30
                try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .contrast]) { issue in
                    guard issue.auditType == .contrast, let frame = issue.element?.frame else { return false }
                    return (frame.minY < fade + 30 && frame.maxY > fade) || (pass == 1 && frame.minY < 62)
                }
                keep("audit-\(page)-\(pass)")
            }
        }
    }

    func testProfileShowsBadgesAndSwitches() {
        let app = launch("profile")
        let explorer = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Vocabulary Explorer'")).firstMatch
        for _ in 0..<6 where !(explorer.exists && explorer.isHittable) { app.swipeUp() }
        XCTAssertEqual(explorer.value as? String, "9 of 15")
        keep("badges")
        let sounds = app.switches["Little sounds"]
        for _ in 0..<4 where !(sounds.exists && sounds.isHittable) { app.swipeUp() }
        XCTAssertEqual(sounds.value as? String, "1")
        sounds.switches.firstMatch.tap()
        expectation(for: NSPredicate(format: "value == '0'"), evaluatedWith: sounds)
        waitForExpectations(timeout: 5)
        keep("switches")
        sounds.switches.firstMatch.tap()
        expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: sounds)
        waitForExpectations(timeout: 5)
    }
}
