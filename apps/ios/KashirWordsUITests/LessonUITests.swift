import XCTest

/// Plays real lessons on demo progress that is held in memory (Debug design gallery).
@MainActor
final class LessonUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch(_ page: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KWGallery", page] + extra
        app.launch()
        XCTAssertTrue(app.buttons["Leave lesson"].waitForExistence(timeout: 10))
        return app
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func settled(_ app: XCUIApplication) -> Bool { app.buttons["continue"].waitForExistence(timeout: 5) }

    /// Right or wrong, the learner can see the right answer above the feedback.
    private func showsRightAnswer(_ app: XCUIApplication) -> Bool {
        let right = app.buttons.matching(NSPredicate(format: "value == 'Correct answer'")).firstMatch
        let panel = app.buttons["continue"]
        for _ in 0..<10 {
            if right.exists, right.isHittable, right.frame.maxY < panel.frame.minY { return true }
            usleep(200_000)
        }
        return false
    }

    /// Tries every remaining target for each token, as a learner who does not know the words would.
    private func solveBoard(_ app: XCUIApplication) {
        let tokens = app.buttons.matching(identifier: "token-1").count + app.buttons.matching(identifier: "token-2").count + app.buttons.matching(identifier: "token-3").count
        for token in 1...tokens {
            for target in 1...tokens {
                let card = app.buttons["token-\(token)"]
                guard card.exists else { break }
                if app.buttons["target-\(target)"].value as? String == "Matched" { continue }
                card.tap()
                app.buttons["target-\(target)"].tap()
                // A matched card leaves the tray with a short animation.
                _ = card.waitForNonExistence(timeout: 0.8)
            }
        }
    }

    private func solveMemory(_ app: XCUIApplication) {
        let count = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'card-'")).count
        for first in 1...count {
            for second in 1...count where second > first {
                let one = app.buttons["card-\(first)"], two = app.buttons["card-\(second)"]
                if one.value as? String == "Matched" { break }
                if two.value as? String == "Matched" { continue }
                XCTAssertTrue(one.wait(for: \.isEnabled, toEqual: true, timeout: 4))
                one.tap()
                two.tap()
            }
        }
    }

    func testChoosingAnAnswerAndMovingOn() {
        for (type, mode) in [("pictureRecognition", "picture"), ("listenAndIdentify", "picture"), ("wordRecognition", "reader")] {
            let app = launch("exercise-\(type)", ["-KWMode", mode])
            let choice = app.buttons["choice-1"]
            XCTAssertTrue(choice.waitForExistence(timeout: 5), type)
            keep("\(type)-open")
            let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'choice-'")).allElementsBoundByIndex.map(\.frame)
            for (index, tile) in tiles.enumerated() {
                XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: 8, dy: 0).contains(tile), "\(type): an answer leaves the screen")
                // SwiftUI can list a button twice with the same frame; only partial overlaps are wrong.
                for other in tiles[(index + 1)...] where !tile.insetBy(dx: -1, dy: -1).contains(other) && !other.insetBy(dx: -1, dy: -1).contains(tile) {
                    XCTAssertFalse(tile.insetBy(dx: 1, dy: 1).intersects(other), "\(type): answers overlap")
                }
            }
            choice.tap()
            XCTAssertTrue(settled(app), type)
            XCTAssertTrue(showsRightAnswer(app), type)
            keep("\(type)-answered")
            app.buttons["continue"].tap()
            XCTAssertTrue(app.buttons["choice-1"].waitForExistence(timeout: 5))
            app.buttons["choice-2"].tap()
            XCTAssertTrue(settled(app), type)
            XCTAssertTrue(showsRightAnswer(app), type)
        }
    }

    func testMatchingByTapping() {
        let app = launch("exercise-audioMatching")
        XCTAssertTrue(app.buttons["token-1"].waitForExistence(timeout: 5))
        solveBoard(app)
        XCTAssertTrue(settled(app))
        keep("audioMatching-done")
    }

    func testMatchingByDragging() {
        let app = launch("exercise-dragDropMatching")
        let token = app.buttons["token-1"]
        XCTAssertTrue(token.waitForExistence(timeout: 5))
        for target in 1...3 where token.exists {
            token.press(forDuration: 0.05, thenDragTo: app.buttons["target-\(target)"])
            _ = token.waitForNonExistence(timeout: 1)
        }
        XCTAssertFalse(token.exists, "the word stays where it belongs")
        keep("dragDropMatching-one-placed")
    }

    func testMemoryCanBeFinished() {
        let app = launch("exercise-memoryMatching")
        XCTAssertTrue(app.buttons["card-1"].waitForExistence(timeout: 5))
        for word in ["Moul", "Boi", "Bidibab"] {
            XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", word)).count, 0, "a face-down card gives nothing away")
        }
        solveMemory(app)
        XCTAssertTrue(settled(app))
        keep("memory-done")
    }

    func testQuickRoundRunsOutOfTimeGently() {
        let app = launch("exercise-quickChallenge")
        XCTAssertTrue(app.buttons["choice-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["continue"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Time’s up. Here it is"].exists)
        keep("quick-time-up")
    }

    func testAWholePicturesLessonEndsInTheCelebration() { playWholeLesson("picture") }
    func testAWholeWordsLessonEndsInTheCelebration() { playWholeLesson("reader") }

    private func playWholeLesson(_ mode: String) {
        let app = launch("lesson", ["-KWMode", mode])
        for _ in 0..<30 {
            if app.staticTexts["You did it"].exists { break }
            if app.buttons["token-1"].exists { solveBoard(app) }
            else if app.buttons["card-1"].exists { solveMemory(app) }
            else if app.buttons["Show me"].exists { keep("build-open"); app.buttons["Show me"].tap() }
            else if app.buttons["choice-1"].exists { app.buttons["choice-1"].tap() }
            guard settled(app) else { return XCTFail("stuck") }
            app.buttons["continue"].tap()
            _ = app.staticTexts["You did it"].waitForExistence(timeout: 1.2)
        }
        XCTAssertTrue(app.staticTexts["You did it"].exists)
        keep("celebration-\(mode)")
    }

    func testExercisesPassTheAccessibilityAudit() throws {
        for type in ["pictureRecognition", "dragDropMatching", "memoryMatching"] {
            let app = launch("exercise-\(type)")
            sleep(2)
            // SwiftUI reports each card's inner node too, without its identifier, so match by label.
            let cards = Set(app.buttons.matching(NSPredicate(format: "identifier MATCHES '(choice|card|token|target)-[0-9]+'")).allElementsBoundByIndex.map(\.label))
            XCTAssertFalse(cards.isEmpty)
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .contrast]) { issue in
                // The audit samples a card's edge as if it were its text. The real ratios of text on
                // every card colour are checked in VisualWorldTests.testLessonTextHasEnoughContrast.
                // An empty label is a face-down card: there is no text to read.
                let label = issue.element?.label ?? ""
                return issue.auditType == .contrast && (label.isEmpty || cards.contains(label))
            }
        }
    }

    func testExercisesWorkAtTheLargestTextSize() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let app = launch("exercise-wordRecognition", large + ["-KWMode", "reader"])
        let choice = app.buttons["choice-2"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        keep("large-text-choice")
        if !choice.isHittable { app.swipeUp() }
        choice.tap()
        XCTAssertTrue(settled(app))
        XCTAssertTrue(app.buttons["continue"].isHittable)
        XCTAssertTrue(showsRightAnswer(app))
        keep("large-text-answered")
    }
}
